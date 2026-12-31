# Privacy Policy

**Effective Date:** June 28, 2026
**Last Updated:** December 26, 2026

ReadStats ("Application", "we", "us") was created by **Tyler Shoemake** ("Service Provider") as a free app. This Privacy Policy explains what information the Application handles, how it is used, and the choices you have. The Application is provided **AS IS**.

By using ReadStats, you agree to the practices described in this policy.

---

## Summary

- ReadStats does **not** require an account and does **not** ask you for personal information.
- All of your reading data (books, sessions, statistics, tags, ratings, and any cover images you add) is stored **locally on your device**.
- If you turn on **Automatic Backup** (Settings → Data → Backup & Restore), a backup of your library is saved to **your own Google Drive** or to **a folder you choose**. See [Automatic Backup](#automatic-backup).
- We do **not** operate any servers and do **not** receive, store, or sell your reading data.
- If you leave **Share Usage Statistics** on, the Application sends **anonymous usage counts and crash reports** to Google Firebase so we can see which features are used and fix crashes, plus **two library totals** (how many books, and total minutes read) that add up to the community totals shown in Settings. These never include your book titles, authors, notes, tags, or any other text you enter. You can turn this off at any time under **Settings → Privacy**. See [Usage Statistics and Crash Reports](#usage-statistics-and-crash-reports).
- The Application does make requests to a small number of **third-party services** to look up book information, download book covers, and load fonts. When it does, those services necessarily receive technical information such as your device's IP address. See [Third-Party Services](#third-party-services) below.

---

## Information You Provide

ReadStats lets you record information about your reading, such as:

- Book details (title, author, page count, format, ISBN, ratings, notes, tags)
- Reading sessions and progress
- Cover images you select from your device or download from a book lookup
- App preferences (theme, fonts, default formats, etc.)

This information is stored **locally on your device** in a SQLite database and in your device's local app storage. It is **not** transmitted to the Service Provider.

---

## Information Collected Automatically

The Service Provider does **not** collect advertising identifiers or precise location, and does not operate any backend that receives your information. The only information collected automatically is the optional usage statistics and crash reports described in the next section.

Like any app that connects to the internet, when the Application contacts a third-party service (see below) that service may automatically receive standard technical request data, including your **IP address**, the request you made, and basic device/network information. This is inherent to making an internet request and is handled by those third parties under their own privacy policies — not by us.

---

## Usage Statistics and Crash Reports

To understand how ReadStats is used and to fix problems, the Application uses **Google Firebase Analytics** and **Firebase Crashlytics**. This is controlled by the **Share Usage Statistics** switch under **Settings → Privacy**, which is on by default. When it is off, nothing is sent.

**What is sent when it is on:**

- **Usage events** — the name of an action and a few simple details, for example "book added (paperback)", "session logged (timer)", "goal created (books, yearly)", "library filtered (format, tags)" — which kinds of filter, never the formats, tags or other values chosen — "top books ranked (year, 5)", "backup exported", "recap shared (calendar, story, WhatsApp)" — which design, shape and app (or "save" or "copy") you chose, never the image or who it went to — which main tab was opened, which pages of the first setup were reached, whether you said you were starting fresh or bringing your books from another app or a backup, and which button was used to start adding a first book (these three on Android only), or which What’s New note was shown, opened or had its button tapped, and which page of the app such a button opened. A few coarse facts about your library are also recorded: its size (such as "25–49 books"), a coarse count of reading sessions (such as "10–24 sessions"), its main format (physical, ebook, audiobook or mixed), whether it is the demo library, whether you have a reading goal, and, in steps of 10%, how much of it is linked to Open Library and how much of its book details are filled in (such as "70–79%") — and, when you check what Open Library has for your books, how much that could be — never which books or details.
- **Library counts** — two numbers: how many books are in your library and the total minutes across your logged reading sessions. They are stored in Google Cloud Firestore under a random anonymous ID that Firebase creates for this install (no name, email or account), together with the time they were last sent. They are sent when they change and about once a week, and are only used to add up the totals of readers, books and hours read shown at the top of Settings. Nothing is sent for the demo library or an empty one. Turning **Share Usage Statistics** off deletes them.
- **Crash reports** — when the app crashes, the technical error and the app state at the time (stack trace, app version, device model, operating system version, free memory and storage).
- **Standard device information** that Firebase attaches to every event: a random app-instance identifier generated by Firebase (reset if you reinstall the app or clear its data), device model, operating system and version, app version, language, and an approximate country/region derived from your IP address.

**What is never sent:** book titles, authors, ISBNs, notes, reviews, tags, ratings, cover images, profile name, reading session details, or anything else you type into the app. Advertising identifiers (the Android advertising ID and Apple's IDFA) and the iOS vendor identifier (IDFV) are not collected, and ad personalization is turned off.

This data is processed by Google under the [Firebase privacy and security terms](https://firebase.google.com/support/privacy) and [Google's Privacy Policy](https://policies.google.com/privacy). It is used only in aggregate, to understand feature usage and stability; it is not used for advertising and is not sold.

---

## Third-Party Services

ReadStats connects to the following third-party services. We do not control these services, and your use of them is subject to their own privacy policies.

| Service | Purpose | What is sent |
|---|---|---|
| **Open Library** (operated by the [Internet Archive](https://archive.org/about/terms.php)) | Search for books, look up books by ISBN, list a book's editions, update a book's details when you ask it to, check what it has for the books in your library when you tap Check Open Library (Library health), fill in missing details of the books you import from another app, unless you switch that off, download book cover images, and look up the year books in a series first came out | Your search terms, ISBNs you scan or enter, the Open Library IDs and ISBN of a book whose editions you browse or that you update from Open Library (or of each book checked when you tap Check Open Library), the ISBN of each book you import with Fill in from Open Library on, the cover images requested, and — for books in a series that have no first-published year — that book's Open Library ID, or its title and author if it has none — plus standard request data such as your IP address |
| **Google Fonts** (operated by [Google](https://policies.google.com/privacy)) | Download and cache the fonts used to display the app | Standard request data such as your IP address |
| **Google Drive** (operated by [Google](https://policies.google.com/privacy)) | Only if you choose Google Drive for **Automatic Backup**: save backups of your library to your own Google Drive and restore them | Your full backup (books, sessions, tags, goals, notes, reviews and cover images), saved to a "ReadStats Backups" folder in your Drive, plus your Google account email to show which account is connected |
| **GitHub** (operated by [GitHub](https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement)) | Download the app-wide totals (readers, books tracked, hours read) shown at the top of Settings, and the notes under **What’s New** (update notes, announcements and their pictures) | Nothing about you or your library — only standard request data such as your IP address |
| **Firebase Analytics, Crashlytics, Firestore, Authentication & App Check** (operated by [Google](https://firebase.google.com/support/privacy)) | Anonymous usage counts, library counts and crash reports (only while **Share Usage Statistics** is on). Authentication creates the anonymous ID; App Check confirms requests come from the genuine app | The events and crash details described in [Usage Statistics and Crash Reports](#usage-statistics-and-crash-reports), plus standard request data such as your IP address |

Google Drive is contacted only while Automatic Backup is set to Google Drive: once a day when your library has changed, when you tap Back up now, and when you restore.

Open Library and Google Fonts requests happen only when the relevant feature is used (for example, searching for a book, scanning a barcode, choosing an edition or a cover, tapping Update from Open Library or Check Open Library, importing books with Fill in from Open Library on, or loading a font), with one exception: when a book in a series has no first-published year, the app looks it up on Open Library in the background, once per book each time the app is opened, so the series can be put in release order. Only that one book's Open Library ID — or its title and author — is sent; nothing else from your library. The GitHub request for the totals happens when Settings is opened (at most once every few minutes); the one for What’s New notes happens when the app is opened or What’s New is viewed (at most about once an hour). A link in a note, such as a survey, opens in your browser only when you tap it, and what you enter there is handled by that site. The totals it downloads are added up from the anonymous library counts above, so readers who turn sharing off are not counted in them. The information sent is limited to what is needed to fulfill the request. We do not send your personal reading library, sessions, or statistics to these services.

---

## Automatic Backup

Automatic Backup is off until you choose where backups go under **Settings → Data → Backup & Restore**: **Google Drive**, or **a folder** you pick on your device (on iPhone, a folder in Files, which can be in iCloud Drive). Once set up:

- Once a day, when your library has changed since the last backup, the Application saves a backup file (the same file **Export a backup file** makes) there. One backup is kept per day for the last 7 days. Tapping **Back up now** saves a separate backup; the last 5 of those are kept. Older backups are removed (for Google Drive, moved to your Drive's trash).
- The Service Provider never receives your backups and cannot access them.

You can turn off automatic backups, or change where they go, at any time on the same screen. Backups already saved stay where they are, for you to keep or delete.

**Google Drive.** The backups go straight from your device to a **ReadStats Backups** folder in **your own Google Drive**. The Application asks only for Google's `drive.file` permission, which lets it see and change **only the files it created**; it cannot see anything else in your Drive. Your Google account email is stored on your device to show which account is connected and is not sent to us. Changing where backups go withdraws the Application's access to your Drive. Google stores the backups under [Google's Privacy Policy](https://policies.google.com/privacy).

**A folder.** The backups are written to the folder you picked, and the Application can reach only that folder. They stay on your device unless the folder is one another service syncs (such as iCloud Drive, Dropbox or OneDrive), in which case that service handles them under its own privacy policy.

---

## Device Permissions

Depending on the features you use, the Application may request the following permissions. You can grant or deny each one, and the related feature simply won't work if denied.

- **Camera** — used to scan a book's barcode/ISBN. Images from the camera are processed on your device to read the code and are not stored or transmitted by us.
- **Photos / Media** — used to let you choose a cover image from your device. Selected images are copied into the app's local storage and are not transmitted by us.
- **Files / Storage** — used to open the backup or library export files (from ReadStats, Goodreads, StoryGraph or Bookmory) that you choose, and to save backups and exports. These files stay on your device or wherever you choose to save or share them.
- **Internet** — used to make the third-party requests described above.

ReadStats does **not** request or use your location.

---

## How Your Information Is Used

Information is used solely to:

- Provide the app's features (tracking books and sessions, showing statistics)
- Look up book details and covers when you ask it to
- Save and restore your preferences
- Import and export data at your request
- Count how often features are used and diagnose crashes (only if **Share Usage Statistics** is on)

We do not use your information for advertising, profiling, or any purpose unrelated to operating the app.

---

## Data Sharing and Disclosure

The Service Provider does **not** sell, rent, or share your data with any third party. The only data that leaves your device is the limited request information sent to the third-party services listed above, the optional usage statistics and crash reports described above, and any data **you** choose to export or share (for example, sharing a Goodreads export through your device's share sheet).

---

## Data Retention and Deletion

Your data remains on your device until you delete it. You have full control:

- Manage or delete your stored data within the Application under **Settings → Data → Delete All Data**.
- A book you delete is kept on your device for 30 days, so you can restore it from **Settings → Data → Recently Deleted**, and is then removed. You can also remove it there at once.
- Export everything as a backup file at any time under **Settings → Data → Backup & Restore → Export a backup file**, or your books as a Goodreads CSV file under **Settings → Data → Import & Export**.
- Uninstalling the Application removes all of its locally stored data from your device.

Because we do not store your reading data on any server, there is nothing for us to delete on your behalf.

Usage statistics are kept by Google Firebase for up to 14 months and crash reports for 90 days, after which they are deleted automatically. Library counts are replaced each time they are sent, deleted as soon as you turn sharing off, and deleted automatically 90 days after they were last sent (for example, after you uninstall the app). They are tied only to the random app-instance identifier, not to your name or account. To stop sending them, turn off **Settings → Privacy → Share Usage Statistics**; uninstalling the app or clearing its data also resets the identifier. To request deletion of data already sent, contact us using the details below.

---

## International Users

The third-party services referenced above may process requests on servers located in the United States or other countries. By using features that contact those services, you understand that the related request data may be processed in those locations under the respective providers' privacy policies.

---

## Children's Privacy

ReadStats is not directed to children under the age of 13 (or the minimum age required in your jurisdiction, such as 16 in parts of the EU). The Application does not knowingly collect personal data from children. Apart from the anonymous usage statistics and crash reports described above, which contain no personal details, no data is collected by the Service Provider, so none is knowingly collected from children. If you believe a child has provided information that should be removed, please contact us.

---

## Security

Your reading data is stored locally on your device and is protected by your device's own security (such as your device passcode or biometrics). Because we do not transmit or store your data on our own servers, it is not exposed to server-side breaches on our part. No method of electronic storage or transmission is 100% secure, and we cannot guarantee absolute security.

---

## Your Rights

Depending on where you live, you may have rights under laws such as the GDPR (EU/UK) or CCPA/CPRA (California), including the right to access, correct, or delete personal data. Because ReadStats stores your reading data only on your device and the Service Provider does not collect or hold it, you can exercise these rights directly at any time by viewing, editing, exporting, or deleting your data within the app. You can withdraw from usage statistics and crash reports at any time by turning off **Settings → Privacy → Share Usage Statistics**, and you can ask us to delete statistics already sent. For any questions, contact us using the details below.

---

## Changes to This Policy

This Privacy Policy may be updated from time to time. When it changes, the "Last Updated" date above will be revised and the updated policy will be posted on the project's GitHub page. Continued use of the Application after an update constitutes acceptance of the revised policy.

---

## Contact Us

If you have any questions about this Privacy Policy, please contact:

📧 **readstatsdev@gmail.com**
🌐 [GitHub Project](https://github.com/tyshoe/ReadStats)
