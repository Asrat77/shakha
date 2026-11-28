# Example: Rails monolith

A server-rendered Rails app with no JavaScript build. Shakha mounts at
`/auth/shakha`, keeps the session in an encrypted cookie, and protects
`/dashboard` with `before_action :authenticate!`.

The app uses the Shakha checkout two directories up
(`gem "shakha", path: "../.."`), so it always runs against the code in this
repo.

## 1. Create Google OAuth credentials

In the [Google Cloud console](https://console.cloud.google.com/apis/credentials),
create an **OAuth client ID** of type **Web application** with this
**Authorized redirect URI**:

```
http://localhost:3000/auth/shakha/google/callback
```

## 2. Run it

```bash
bundle install
bin/rails db:prepare
GOOGLE_CLIENT_ID=... GOOGLE_CLIENT_SECRET=... bin/rails s
```

Open http://localhost:3000, click **Sign in with Google**, and you land on the
dashboard with your profile and active sessions. **Sign out** deletes the
session.

## 3. Run its tests

```bash
bin/rails test
```

The tests use `Shakha::TestHelpers` (see `docs/testing.md` in the repo root)
to sign in against a stubbed Google, so they need no credentials or network.

## Where the Shakha parts are

- `config/routes.rb`: mounts the engine.
- `app/controllers/application_controller.rb`: includes
  `Shakha::ControllerHelpers`, which gives every controller and view
  `current_user`, `current_session`, `signed_in?`, and `authenticate!`.
- `app/controllers/dashboard_controller.rb`: `before_action :authenticate!`.
  A browser is redirected to Shakha's sign-in page and comes back to
  `/dashboard` afterwards; a `fetch()` call gets a 401 instead.
- `app/views/layouts/application.html.erb`: the sign-out button
  (`DELETE /auth/shakha/sign_out`).
- `config/initializers/shakha.rb` and `db/migrate/`: written by
  `bin/rails generate shakha:install`.
