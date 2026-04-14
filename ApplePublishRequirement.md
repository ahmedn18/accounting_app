You can publish this as a local-first App Store app. Apple does not require a backend for a budgeting app like this. The important distinction is:

- `Worldwide distribution`: yes, totally possible with on-device SQLite only.
- `Shared data across devices`: no, not without some sync mechanism like iCloud/CloudKit or a server.

Right now the app already stores its data locally in `Application Support` through SQLite in [SQLiteDatabase.swift](/Users/ahmednader/Developer/accounting_app/AccountingApp/Database/SQLiteDatabase.swift#L40) and [SQLiteDatabase.swift](/Users/ahmednader/Developer/accounting_app/AccountingApp/Database/SQLiteDatabase.swift#L785).

**App Store Steps**
1. Join the Apple Developer Program.
It’s an annual membership, and you need it to distribute on the App Store.

2. Finalize the app identity.
Use a production app name, a stable bundle ID, final app icon, signing team, version number, and build number.

3. Create the app record in App Store Connect.
You’ll set the app name, category, primary language, SKU, and bundle ID.

4. Prepare the App Store metadata.
You’ll need the description, subtitle, keywords, support URL, privacy policy URL, screenshots, age rating, and release notes. Apple also lets you localize this metadata.

5. Answer App Privacy honestly.
If the app truly keeps everything on-device and you don’t add analytics, ads, or remote SDKs, App Store Connect allows the `No, we do not collect data from this app` path.

6. Set pricing and availability.
You can release in all `175` countries/regions or only selected ones.

7. Archive and upload the build from Xcode.
Apple says uploads can be done with Xcode, and as of `April 28, 2026`, uploads must be built with `Xcode 26` or later using the current SDKs. Your Xcode `26.2` setup is on the right track.

8. Test with TestFlight first.
Not strictly required, but I strongly recommend it before App Review.

9. Submit for review and choose a release option.
Manual release is usually safest for a first launch.

**What Can Stay Local**
- SQLite can stay the main database.
- No account system is required.
- No backend is required.
- Offline-first is completely fine.

Inference from Apple’s file-system guide plus your code:
- Because your database is stored in `Library/Application Support`, it should live inside the app sandbox on the phone and be included in normal device/iCloud backups by default unless you explicitly exclude it from backup.
- If the user deletes the app, that sandbox data is typically removed unless restored from backup or imported again.

**What I’d Change To Make It “Global-Ready”**
1. Add localization.
Right now I don’t see any `.xcstrings` or `.strings` resources, so the app is effectively English-only. For public release, we should at least support English cleanly and make the app localizable.

2. Add an explicit currency setting.
The good news is the app already formats currency from the device locale in [BudgetModels.swift](/Users/ahmednader/Developer/accounting_app/AccountingApp/Models/BudgetModels.swift#L246). The weak point is that this ties the budget display to the phone’s current locale. For a global app, I’d store a preferred currency code in SQLite per app or per session.

3. Add export/import.
If you want no server, this is the biggest quality-of-life feature. Let users export their data as JSON/CSV, or even a database backup, and re-import it on another device.

4. Add database migrations.
The schema is created directly in [SQLiteDatabase.swift](/Users/ahmednader/Developer/accounting_app/AccountingApp/Database/SQLiteDatabase.swift#L625), but there isn’t a real migration/versioning layer yet. For App Store updates, this matters a lot so future releases don’t risk breaking existing user data.

5. Add better data protection.
Since this is financial data, I’d add file protection and optionally a Face ID / passcode app lock.

6. Add onboarding and recovery tools.
A first-run guide, empty states, reset data, export backup, import backup, and maybe sample data make the app feel much more public-ready.

7. Improve accessibility.
Dynamic Type, VoiceOver labels, contrast, and button hit targets matter more once strangers use the app.

8. Add a simple support site and privacy policy.
Even with a local-only app, Apple still requires a privacy policy URL for iOS.

**The Big Constraint**
If you want `no server` and also `no iCloud sync`, then every device is its own island.

That means:
- Your iPhone has its own SQLite database.
- Another iPhone has a different SQLite database.
- There is no automatic merge between them.

So the best no-server model is usually:
- `Primary storage`: local SQLite on-device
- `Portability`: export/import
- `Recovery`: device/iCloud backup
- `No live sync`: accepted as a product limitation

That is a very valid v1.

**My Recommendation**
I would ship this app as a `global local-first app`, not as a cloud app.

That means:
- keep SQLite on-device
- no accounts
- no backend
- add localization
- add currency settings
- add export/import
- add migration/versioning
- add security/privacy polish
- publish worldwide through App Store Connect

**Sources**
- [Apple Developer Program](https://developer.apple.com/programs/)
- [Enroll in the Apple Developer Program](https://developer.apple.com/help/account/membership/enrolling-in-the-app)
- [View and edit app information](https://developer.apple.com/help/app-store-connect/create-an-app-record/view-and-edit-app-information/)
- [Required App Store Connect properties](https://developer.apple.com/help/app-store-connect/reference/app-information/required-localizable-and-editable-properties/)
- [Manage app privacy](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy)
- [Upload builds](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/)
- [Overview of submitting for review](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/overview-of-submitting-for-review)
- [Manage availability on the App Store](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-for-your-app-on-the-app-store/)
- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [SDK minimum requirements](https://developer.apple.com/news/upcoming-requirements/?id=02032026a)
- [Apple localization guidance](https://developer.apple.com/localization/)
- [Apple file-system guide](https://developer.apple.com/library/archive/documentation/FileManagement/Conceptual/FileSystemProgrammingGuide/FileSystemOverview/FileSystemOverview.html)

1. If you want, I can turn this into a concrete release checklist for this exact repo.
2. If you want, I can start implementing the highest-value no-server improvements first: `currency setting`, `export/import`, and `database migrations`.
