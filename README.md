# price_sphere_app

## Firebase user-data sync

Firebase Auth identifies each account. User-owned Firestore data is stored
under `users/{uid}/{collection}/{documentId}` for items, price entries,
receipts and receipt pages, alerts, user prices, shopping items, posts,
community posts, and follows. The profile/settings document remains at
`users/{uid}`. Shared comments are stored at
`community_posts/{postId}/comments/{commentId}` and readable by signed-in users.
Static catalog and sample feed content remain bundled with the app.

SQLite is the offline cache and the source for the one-time local-data import.
Stable local IDs make the import safe to retry. Local writes are queued and
retried when sync is available; Firestore snapshot listeners refresh the cache
and screens. Local data is isolated by signed-in UID.

Receipt metadata and Drive file IDs sync to Firestore. Receipt image files stay
on the device and may optionally be backed up to Google Drive. Firebase
Storage is not used.

Account deletion reauthenticates the user, removes the user's Firestore
collections, profile document, and authored community comments, then deletes
the Firebase Auth account. Local receipt photos and Drive copies are
intentionally left untouched.

### Firestore security rules

`firestore.rules` restricts the profile and all nested user collections to the
authenticated owner. Signed-in users can read shared comments, while the
collection-group cleanup query can read only comments authored by its caller.
Only comment authors can create or delete comments. Review the existing rules
in Firebase Console first: deploying this file replaces the project's current
Firestore rules. Once the existing rules have been reviewed and the replacement
is approved, publish them with:

```powershell
firebase deploy --only firestore:rules --project price-sphere
```

The collection-group index for authored-comment cleanup is declared in
`firestore.indexes.json`. Publish it with:

```powershell
firebase deploy --only firestore:indexes --project price-sphere
```

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
