# TBK Account Viewer

TBK is a native SwiftUI iOS app backed by an Express API and a local SQLite database. Customers sign in, switch between their accounts, view balances in KWD, and edit account nicknames on the Account Details screen.

## Run the backend

Use a Node.js version that supports `node:sqlite`. From the repository root, run:

```bash
cd bank-api
npm ci
node db.js
node server.js
```

Keep the server running. In another Terminal tab, check that the API is up:

```bash
curl -i http://127.0.0.1:3000/up
```

## Run the iOS app

1. Open the `.xcodeproj` inside `TBK/` in Xcode.
2. Select an iPhone Simulator and press **⌘R**.
3. Sign in with one of the demo customers below.

The simulator app connects to the local API at `http://127.0.0.1:3000`.

## Demo credentials

| Customer number | Password | Accounts |
|---|---|---|
| `123456789` | `demo1234` | `001234567`, `001234568` |
| `234567890` | `demo2345` | `002345670`, `002345671` |
| `345678901` | `demo3456` | `003456780`, `003456781` |

Sign in, pick an account, and save a new nickname. Sign out and back in to verify that the nickname persists. Then switch to a different demo customer to show that the account list changes with the signed-in customer.

## Application communication

```mermaid
sequenceDiagram
    participant App as SwiftUI app
    participant API as Express API
    participant DB as SQLite

    App->>API: POST /login with customer number and password
    API->>DB: Read password hash
    API->>API: Verify password
    API->>DB: Store session token hash and expiration
    API-->>App: Return session token

    App->>API: GET /accounts with bearer token
    API->>DB: Validate session and load customer accounts
    API-->>App: Return account list

    App->>API: PATCH /accounts/{account_number} with token and nickname
    API->>DB: Validate session and update account owned by customer
    API-->>App: Return updated account
```

## Implementation notes

- Customer numbers are nine-digit integers. Account numbers are unique nine-character strings, which preserve leading zeros.
- Nicknames can contain up to 255 characters. Saving a blank nickname clears it.
- Express uses the verified session to determine which accounts the customer can view and edit.
- The app keeps the session token in memory. Sign-out clears it from the app, and the server-side session expires after one hour.
