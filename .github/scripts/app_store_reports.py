"""Copies App Store Connect Analytics and TestFlight numbers into a private
Google Sheet.

Run daily by .github/workflows/app_store_reports.yml. Each Apple report gets
its own tab holding Apple's rows as they are, so the dashboard can be
redesigned without asking Apple again. The Sheet belongs to the project owner
and is shared only with this job's service account.

TestFlight only gives running totals for each build, so every day's totals are
kept: that's what lets the dashboard say what changed in a week. Testers' names
and emails are never copied.

This repository is public, and so are its logs: NEVER print report contents.

  python app_store_reports.py --request   once, with an Admin key: asks Apple
                                          to start daily reports, and for all
                                          past data
  python app_store_reports.py             daily: fetches whatever is new

Environment: ASC_ISSUER_ID, ASC_KEY_ID, ASC_PRIVATE_KEY (the .p8 file's
text), SHEET_ID (from the Sheet's address) and GOOGLE_CREDENTIALS (the service
account key community_stats.py already uses).
"""

import csv
import gzip
import io
import json
import os
import sys
import time
import traceback

import jwt
import requests

APP_ID = "6748966946"
API = "https://api.appstoreconnect.apple.com"
SHEETS = "https://sheets.googleapis.com/v4/spreadsheets"

# Left out: dozens of technical reports about iOS features. Everything about
# the store page, downloads and use is copied.
SKIP = ("FRAMEWORK_USAGE", "PERFORMANCE")

# Same on every row, so not worth a column.
DROP = ("App Name", "App Apple Identifier")
PROCESSED = "Processed"

# Platform App Installs has its own name for the Date column.
RENAME = {"Install Day": "Date"}

BUILDS = "TestFlight builds"
COUNTS = {  # The column, and Apple's name for it.
    "Invites": "inviteCount",
    "Installs": "installCount",
    "Sessions": "sessionCount",
    "Crashes": "crashCount",
    "Feedback": "feedbackCount",
}
BUILDS_HEAD = [
    *("Date", "Build id", "Version", "Build", "Uploaded", "Expires"),
    *COUNTS,
    "Status",
]
FEEDBACK = "TestFlight feedback"
FEEDBACK_HEAD = ["Id", "Date", "Version", "Build", "Kind", "Comment", "Device", "System"]
CHECKED = "TestFlight"

LOG = "Job log"
LOG_HEAD = ["Id", "Report", "Processed"]


def wanted(name):
    """Apple's Detailed reports drop groups under 5 people, which leaves more
    in a month than in a day. The others are exact, so daily."""
    return "MONTHLY" if name.endswith("Detailed") else "DAILY"


def send(http, method, url, **kwargs):
    """One request, retried when the other side is busy or has a hiccup."""
    for attempt in range(6):
        r = http.request(method, url, timeout=120, **kwargs)
        if r.status_code != 429 and r.status_code < 500:
            break
        time.sleep(2**attempt * 2)
    return r


class Apple:
    """App Store Connect API calls, signed with a short-lived token."""

    def __init__(self, issuer, key_id, private_key):
        self.issuer, self.key_id, self.private_key = issuer, key_id, private_key
        self.http = requests.Session()
        self._token, self._until = None, 0

    def _headers(self):
        now = int(time.time())
        if now > self._until - 300:
            self._until = now + 900
            self._token = jwt.encode(
                {
                    "iss": self.issuer,
                    "iat": now,
                    "exp": self._until,
                    "aud": "appstoreconnect-v1",
                },
                self.private_key,
                algorithm="ES256",
                headers={"kid": self.key_id, "typ": "JWT"},
            )
        return {"Authorization": f"Bearer {self._token}"}

    def call(self, method, url, **kwargs):
        r = send(self.http, method, url, headers=self._headers(), **kwargs)
        if not r.ok:
            try:
                why = "; ".join(e.get("title", "") for e in r.json()["errors"])
            except (ValueError, KeyError):
                why = "no reason given"
            hint = {
                401: " Check ASC_ISSUER_ID, ASC_KEY_ID and ASC_PRIVATE_KEY.",
                403: " The key's role doesn't allow this: the first run needs"
                " Admin, daily reports need Sales and Reports, and TestFlight"
                " needs Developer.",
            }.get(r.status_code, "")
            raise SystemExit(f"Apple said {r.status_code}: {why}.{hint}")
        return r.json()

    def pages(self, path, **params):
        """Every item of a list, following Apple's `next` links."""
        url, params = API + path, {"limit": 200, **params}
        while url:
            body = self.call("GET", url, params=params)
            yield from body["data"]
            # The next link already carries the parameters.
            url, params = body.get("links", {}).get("next"), None

    def linked(self, path, **params):
        """Like pages(), but each item comes with the items it links to."""
        url, params = API + path, {"limit": 200, **params}
        while url:
            body = self.call("GET", url, params=params)
            near = {(i["type"], i["id"]): i for i in body.get("included", [])}
            for item in body["data"]:
                links = item.get("relationships", {})
                found = {}
                for name, link in links.items():
                    ref = link.get("data")
                    if isinstance(ref, dict):
                        found[name] = near.get((ref["type"], ref["id"]), ref)
                yield item, found
            url, params = body.get("links", {}).get("next"), None

    def rows(self, instance_id):
        """An instance's rows. Its files' links are pre-signed: no token."""
        rows = []
        for s in self.pages(f"/v1/analyticsReportInstances/{instance_id}/segments"):
            r = send(requests, "GET", s["attributes"]["url"])
            if not r.ok:
                raise SystemExit(f"Apple's file download failed ({r.status_code})")
            text = gzip.decompress(r.content).decode("utf-8-sig")
            for row in csv.DictReader(io.StringIO(text), delimiter="\t"):
                rows.append({RENAME.get(k, k): v for k, v in row.items()})
        return rows


class Sheet:
    """The Google Sheet, one table per tab."""

    CHUNK = 5000  # Rows per write.

    def __init__(self, sheet_id, http):
        self.base, self.http = f"{SHEETS}/{sheet_id}", http
        found = self.call("GET", "?fields=sheets.properties(sheetId,title)")
        self.tabs = {
            s["properties"]["title"]: s["properties"]["sheetId"]
            for s in found.get("sheets", [])
        }

    def call(self, method, path, **kwargs):
        r = send(self.http, method, self.base + path, **kwargs)
        if not r.ok:
            hint = {
                403: " Turn on the Google Sheets API for the Firebase project, and"
                " share the Sheet with the service account's email as Editor.",
                404: " Check SHEET_ID.",
            }.get(r.status_code, "")
            raise SystemExit(f"Google Sheets said {r.status_code}.{hint}")
        return r.json()

    def read(self, tab):
        """A tab's heading and rows, as text."""
        if tab not in self.tabs:
            return [], []
        where = requests.utils.quote(f"'{tab}'", safe="")
        values = self.call("GET", f"/values/{where}").get("values", [])
        return (values[0], values[1:]) if values else ([], [])

    def write(self, tab, head, rows):
        """Replaces a tab's table. Written over the old one before the tab is
        cut to size, so a failed run never leaves it empty."""
        if tab not in self.tabs:
            made = self.call(
                "POST",
                ":batchUpdate",
                json={"requests": [{"addSheet": {"properties": {"title": tab}}}]},
            )
            self.tabs[tab] = made["replies"][0]["addSheet"]["properties"]["sheetId"]
        table = [head, *rows]
        self._size(tab, max(len(table), 2), len(head), grow=True)
        for i in range(0, len(table), self.CHUNK):
            where = requests.utils.quote(f"'{tab}'!A{i + 1}", safe="")
            # RAW: dates and versions stay exactly as Apple wrote them.
            self.call(
                "PUT",
                f"/values/{where}?valueInputOption=RAW",
                json={"values": table[i : i + self.CHUNK]},
            )
        self._size(tab, max(len(table), 2), len(head))

    def _size(self, tab, rows, cols, grow=False):
        if grow:
            q = "?fields=sheets.properties(sheetId,gridProperties)"
            grid = next(
                s["properties"]["gridProperties"]
                for s in self.call("GET", q)["sheets"]
                if s["properties"]["sheetId"] == self.tabs[tab]
            )
            rows, cols = max(rows, grid["rowCount"]), max(cols, grid["columnCount"])
        size = {"rowCount": rows, "columnCount": cols, "frozenRowCount": 1}
        self.call(
            "POST",
            ":batchUpdate",
            json={
                "requests": [
                    {
                        "updateSheetProperties": {
                            "properties": {
                                "sheetId": self.tabs[tab],
                                "gridProperties": size,
                            },
                            "fields": "gridProperties(rowCount,columnCount,"
                            "frozenRowCount)",
                        }
                    }
                ]
            },
        )


def request_reports(apple, sheet):
    """Asks for ongoing daily reports and one copy of everything so far."""
    existing = {
        r["attributes"]["accessType"]: r["id"]
        for r in apple.pages(f"/v1/apps/{APP_ID}/analyticsReportRequests")
        if not r["attributes"].get("stoppedDueToInactivity")
    }
    ids = {}
    for kind in ("ONGOING", "ONE_TIME_SNAPSHOT"):
        if kind in existing:
            ids[kind] = existing[kind]
            print(f"{kind}: already requested")
            continue
        made = apple.call(
            "POST",
            f"{API}/v1/analyticsReportRequests",
            json={
                "data": {
                    "type": "analyticsReportRequests",
                    "attributes": {"accessType": kind},
                    "relationships": {
                        "app": {"data": {"type": "apps", "id": APP_ID}}
                    },
                }
            },
        )
        ids[kind] = made["data"]["id"]
        print(f"{kind}: requested")
    _, log = sheet.read(LOG)
    log = [r for r in log if r[1] != "Request"]
    sheet.write(LOG, LOG_HEAD, [[i, "Request", k] for k, i in ids.items()] + log)
    print("Done. Apple takes one to two days to prepare the first files.")


def merge(head, rows, new):
    """Adds instances to a table. Apple re-sends whole days, so for each date
    only the rows from the newest instance stay."""
    table = [dict(zip(head, r)) for r in rows]
    for processed, found in sorted(new, key=lambda n: n[0]):
        newest = {}
        for r in table:
            newest[r["Date"]] = max(newest.get(r["Date"], ""), r[PROCESSED])
        take = {r["Date"] for r in found if newest.get(r["Date"], "") <= processed}
        table = [r for r in table if r["Date"] not in take]
        table += [
            {**{k: v for k, v in r.items() if k not in DROP}, PROCESSED: processed}
            for r in found
            if r["Date"] in take
        ]
    names = list(dict.fromkeys(k for r in table for k in r if k != PROCESSED))
    head = names + [PROCESSED]
    table.sort(key=lambda r: r["Date"])
    return head, [[r.get(k) or "" for k in head] for r in table]


def fetch(apple, sheet):
    _, log = sheet.read(LOG)
    ids = [r[0] for r in log if r[1] == "Request"]
    if not ids:
        raise SystemExit("Nothing requested yet: do the first run, with the box ticked.")
    have = {r[0] for r in log}
    new, ready = {}, False
    for request_id in ids:
        for report in apple.pages(f"/v1/analyticsReportRequests/{request_id}/reports"):
            ready = True
            name = report["attributes"]["name"]
            if report["attributes"]["category"] in SKIP:
                continue
            for inst in apple.pages(f"/v1/analyticsReports/{report['id']}/instances"):
                about = inst["attributes"]
                if inst["id"] not in have and about["granularity"] == wanted(name):
                    new.setdefault(name, []).append((about["processingDate"], inst["id"]))
    copied, undated = 0, []
    for name, instances in new.items():
        found = [(day, apple.rows(i)) for day, i in instances]
        if any("Date" not in r for _, rows in found for r in rows):
            # Not logged, so it's copied once RENAME knows its date column.
            undated.append(name)
            continue
        if any(rows for _, rows in found):
            sheet.write(name, *merge(*sheet.read(name), found))
        # Logged only once the rows are in, so a failed run is simply redone.
        log += [[i, name, day] for day, i in instances]
        sheet.write(LOG, LOG_HEAD, log)
        copied += len(instances)
    if ready:
        print(f"Copied {copied} new files from Apple")
    else:
        print("Apple is still preparing the first files. Nothing to do yet.")
    if undated:
        raise SystemExit("No Date column, add its name to RENAME: " + ", ".join(undated))


def status(build, detail):
    """Apple's word for where a build stands, chosen the way App Store Connect
    does: expired first (it can be done by hand, before the date), then outside
    testers, then the team for a build only they can get."""
    if build.get("expired"):
        return "EXPIRED"
    outside = detail.get("externalBuildState") or ""
    if outside in ("", "NOT_APPLICABLE"):
        return detail.get("internalBuildState") or ""
    return outside


def testflight(apple, sheet):
    """Today's totals and status for each build, and any feedback that isn't
    here yet."""
    today = time.strftime("%Y-%m-%d", time.gmtime())
    _, old = sheet.read(BUILDS)
    width = len(BUILDS_HEAD)
    old = [(r + [""] * width)[:width] for r in old]
    before = {}
    for row in old:
        if row[0] < today:
            before[row[1]] = row
    names, new = {}, []
    builds = apple.linked(
        "/v1/builds",
        **{
            "filter[app]": APP_ID,
            "include": "preReleaseVersion,buildBetaDetail",
            "fields[builds]": "version,uploadedDate,expirationDate,expired,"
            "preReleaseVersion,buildBetaDetail",
            "fields[preReleaseVersions]": "version",
            "fields[buildBetaDetails]": "internalBuildState,externalBuildState",
        },
    )
    for build, near in builds:
        about, version = build["attributes"], near.get("preReleaseVersion")
        name = (version or {}).get("attributes", {}).get("version", "")
        names[build["id"]] = (name, about["version"])
        total = dict.fromkeys(COUNTS.values(), 0)
        use = apple.call("GET", f"{API}/v1/builds/{build['id']}/metrics/betaBuildUsages")
        for part in use["data"]:
            for point in part.get("dataPoints", []):
                for k in total:
                    total[k] += point.get("values", {}).get(k) or 0
        row = [today, build["id"], name, about["version"]]
        row += [(about.get(k) or "")[:10] for k in ("uploadedDate", "expirationDate")]
        row += [str(total[k]) for k in COUNTS.values()]
        detail = near.get("buildBetaDetail") or {}
        row.append(status(about, detail.get("attributes") or {}))
        # A build that didn't change keeps its last row, so the tab stays small.
        if before.get(build["id"], [])[1:] != row[1:]:
            new.append(row)
    kept = [r for r in old if r[0] != today]
    if kept or new:
        sheet.write(BUILDS, BUILDS_HEAD, kept + new)

    _, notes = sheet.read(FEEDBACK)
    have, count = {r[0] for r in notes}, 0
    for kind in ("Screenshot", "Crash"):
        sent = apple.linked(
            f"/v1/apps/{APP_ID}/betaFeedback{kind}Submissions",
            **{
                "include": "build",
                "fields[builds]": "version",
                f"fields[betaFeedback{kind}Submissions]": "createdDate,comment,"
                "deviceModel,osVersion,build",
            },
        )
        for note, near in sent:
            if note["id"] in have:
                continue
            about, build = note["attributes"], near.get("build")
            version, number = names.get(build["id"], ("", "")) if build else ("", "")
            row = [note["id"], (about.get("createdDate") or "")[:10], version, number, kind]
            row += [about.get(k) or "" for k in ("comment", "deviceModel", "osVersion")]
            notes.append(row)
            count += 1
    if count:
        notes.sort(key=lambda r: r[1])
        sheet.write(FEEDBACK, FEEDBACK_HEAD, notes)

    _, log = sheet.read(LOG)
    log = [r for r in log if r[1] != CHECKED]
    sheet.write(LOG, LOG_HEAD, log + [["", CHECKED, today]])
    print(f"TestFlight: checked {len(names)} builds, {len(new)} changed, {count} new notes")


def main():
    from google.auth.transport.requests import AuthorizedSession
    from google.oauth2 import service_account

    apple = Apple(
        os.environ["ASC_ISSUER_ID"].strip(),
        os.environ["ASC_KEY_ID"].strip(),
        os.environ["ASC_PRIVATE_KEY"].strip() + "\n",
    )
    google = service_account.Credentials.from_service_account_info(
        json.loads(os.environ["GOOGLE_CREDENTIALS"]),
        scopes=["https://www.googleapis.com/auth/spreadsheets"],
    )
    sheet = Sheet(os.environ["SHEET_ID"].strip(), AuthorizedSession(google))
    failed = []
    for job in (request_reports if "--request" in sys.argv else fetch, testflight):
        try:
            job(apple, sheet)
        except SystemExit as why:  # One part failing shouldn't stop the other.
            print(f"{job.__name__}: {why}")
            failed.append(job.__name__)
        except Exception:
            traceback.print_exc()
            failed.append(job.__name__)
    if failed:
        raise SystemExit("Didn't finish: " + ", ".join(failed))


if __name__ == "__main__":
    main()
