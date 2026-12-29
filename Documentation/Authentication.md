# Local accounts

Univestal keeps accounts on the device. Signing out closes the session. Relaunching the app requires a new login. New usernames need at least three characters after trimming surrounding whitespace. Passwords need six characters. The login screen accepts older, shorter credentials.

## Identity and data

The Keychain record holds a random account ID and a salted PBKDF2-HMAC-SHA256 verifier. The service upgrades older SHA-256 verifiers after a successful password check. The session opens the Core Data database for that account before showing the home tabs. Each account also has its own profile image.

Older versions used one database for every account. A single legacy account continues using that database. If the device has multiple legacy accounts, the app keeps the old database separate and starts each user with an empty watchlist and a new practice portfolio. The old records have no owner information. The app does not automatically merge or delete that shared history.

## Local configuration

The app can build without API keys. For news and stock quotes, copy `Univestal/Local/Config.example.plist` to `Univestal/Local/Config.plist` and fill in `NEWS-API` and `FINNHUB-KEY`. On an existing checkout, copy only those two entries from the old `Univestal/Config.plist`. Git ignores both private paths. Xcode copies the Local directory into the app. Use a server for any credentials that must remain private in distributed builds.

## Verification

The unit tests use temporary Core Data stores and deterministic substitutes for Keychain and network responses. The UI test creates a uniquely named local account, signs out, signs back in, and deletes the test account. Run it on an iPhone simulator in Xcode using the Univestal scheme.
