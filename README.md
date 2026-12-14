# price_sphere_app

## Firebase user-data sync

Firebase Auth identifies each account. User-owned Firestore data is stored
under `users/{uid}/{collection}/{documentId}` for items, price entries,
receipts and receipt pages, alerts, user prices, shopping items, posts,
community posts, and follows. The profile/settings document remains at
`users/{uid}`. Shared comments are stored at
`community_posts/{postId}/comments/{commentId}` and readable by signed-in users.
Community feed posts are also published at `community_posts/{postId}` with the
author UID and display name so signed-in users see new posts live and can open
a private conversation with the post author. The private user-data copy stays
available for account sync.
Static catalog and sample feed content remain bundled with the app.

Direct messages use `conversations/{conversationId}` and its `messages`
subcollection. Only the two conversation participants can read its messages;
only the authenticated sender can create or delete their own messages.
Conversations track unread message counts for each participant, which update the
in-app Messages badge and clear when the recipient opens the chat. Community
likes are stored per user and update the shared post count in real time.
`public_profiles/{uid}` contains only the user's display name for signed-in
user search; email addresses are not published.

Purchase history is private unless a user enables **Share purchase prices** in
Settings. With consent, matching purchase entries are copied to
`shared_prices/{recordId}` with the product, price, store, purchase date, and
owner UID. Other signed-in users can compare catalog records on a product page
and search custom product names in Find in stores.
Turning sharing off removes the user's shared records. Receipt images and
email addresses are never copied to this collection.

SQLite is the offline cache and the source for the one-time local-data import.
Stable local IDs make the import safe to retry. Local writes are queued and
retried when sync is available; Firestore snapshot listeners refresh the cache
and screens. Local data is isolated by signed-in UID.

Receipt metadata and Drive file IDs sync to Firestore. Receipt image files stay
on the device and may optionally be backed up to Google Drive. Firebase
Storage is not used.

Account deletion reauthenticates the user, removes the user's Firestore
collections, profile document, authored community comments and messages,
public profile, and shared prices, then deletes the Firebase Auth account.
Messages authored by other participants remain in their conversation history.
Local receipt photos and Drive copies are intentionally left untouched.

### Firestore security rules

`firestore.rules` restricts private profiles and nested data to the
authenticated owner, validates public display names, limits chats to their two
participants, and allows shared purchase writes only when the owner has opted
in. Signed-in users can read shared comments and shared purchase records.
Review the existing rules in Firebase Console first: deploying this file
replaces the project's current Firestore rules. Once the existing rules have
been reviewed and the replacement is approved, deploy both the rules and the
required indexes from the repository root:

```powershell
firebase deploy --only firestore:rules,firestore:indexes --project price-sphere
```

The indexes for the inbox query, community price comparison, and existing
authored-comment cleanup query are declared in `firestore.indexes.json`. Index
creation can take several minutes; wait until Firebase reports each index as
ready before testing the related screen.

### Firebase Console setup

1. Open the `price-sphere` project in Firebase Console and confirm that
   **Firestore Database** is already created. Keep the existing database and
   region; do not create a second database for these features.
2. Under **Authentication → Sign-in method**, keep the sign-in providers used
   by the app enabled (Email/Password and Google, if Google sign-in is used).
   Both messaging and shared-price comparison require a signed-in user.
3. Review the current **Firestore Database → Rules** before deploying. The
   repository rules replace the existing rules, so merge any project-specific
   rules before approving the deployment.
4. From the project root, run the deployment command above. The app creates
   public profile documents when a signed-in user's name is synchronized; chat
   and shared-price records are created when users use those features.
5. Test with two separate accounts: search for each other's display names and
   send a message; then enable price sharing on one account and confirm that
   its catalog purchase records appear on the other account's product page.
   Turn sharing off and confirm those records disappear.

Basic chat and price sharing use Firestore directly; Cloud Functions, Firebase
Storage, and FCM are not required. Push notifications for new messages would be
an optional later feature requiring FCM setup and a trusted server trigger.

## Price comparison on the free Spark plan

This app is built to run entirely on the **free Spark** plan. There are no
Cloud Functions and no scraping: Cloud Functions / Cloud Run and Firebase App
Hosting all require a billing account (Blaze), so they are intentionally not
used.

Prices come from four free sources, cheapest first in every list:

1. **Live price you saved** - open the store from *Find in stores*, then save
   the price you see. Stored on the phone (SharedPreferences).
2. **Your own purchases** - My Prices entries and receipt items.
3. **Other users' shared purchases** - shared_prices, only for users who turn
   on *Share purchase prices*.
4. **Bundled catalog estimates** - the sample prices in market_data.dart.

MarketRepository.compare merges them per mall and each price is labelled
*Community price*, *Added by you* or *Sample estimate*. The Home search and the
product page always show the cheapest available option first.

| Screen | Shows |
| --- | --- |
| Home search | results cheapest-first with the price source, plus a live comparison of the top result |
| Product page | LivePriceRow (source + Reload + Stores) and a source label per mall |
| Find in stores | other users' purchases for the text, each store's search page to open, and "save the price you see" |

Deploy only the Firestore rules and indexes (no functions, all free):

```powershell
firebase deploy --only firestore:rules,firestore:indexes --project price-sphere
```

There is no web scraping and no price API: the user checks the store page
themselves and can record what they see, which keeps the app free and avoids
store anti-bot blocking. If you ever want automatic scraping, that needs the
Blaze plan and the unctions/ Cloud Function this project no longer ships.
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
