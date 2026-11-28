# Upgrading Shakha

Each section covers one step. To jump several versions, apply them in order.
The [CHANGELOG](../CHANGELOG.md) has the full list of changes.

## 0.9 to 1.0

1.0 is the first release covered by the [stability contract](public-api.md).
There is no migration.

**`authenticate!` returns 401 to non-browser requests.** It used to redirect
anything that was not explicitly JSON, which meant a `fetch()` call with the
default `Accept: */*` got a 302 to the sign-in page. Now only a browser page
load (an `Accept` header that includes `text/html`, not XHR, in a
non-API controller of a non-`api_only` app) is redirected. Everything else gets
`401 {"error":"Authentication required"}`.

- If you added `defaults: { format: :json }` to routes, or sent
  `Accept: application/json` from your frontend, only to get a 401, you can
  drop it.
- If a client relied on the redirect without sending `text/html` (a WebView, a
  script that follows redirects), send `Accept: text/html` or handle the 401.
- The redirect now goes to wherever the engine is mounted instead of always to
  `/auth/shakha`.

**Cookie sessions now authenticate host controllers.** In 0.9 and earlier,
`current_user` in your own controllers ignored the encrypted session cookie
and only read `Authorization: Bearer`. The engine's own endpoints were
affected the same way. Monolith apps that signed users in through the callback
saw them as signed out. Nothing needs changing, but if you worked around it
(for example by reading the cookie yourself), you can remove the workaround.

**`redirect_token_delivery = :token` is deprecated.** It still works and now
warns through `Shakha.deprecator`. It will be removed in 2.0. Switch to the
default `:exchange_code`: the callback redirects with `?code=`, and your
frontend swaps it for the token:

```js
const res = await fetch("/auth/shakha/session/exchange", {
  method: "POST",
  headers: { "Content-Type": "application/json" },
  body: JSON.stringify({ code: new URLSearchParams(location.search).get("code") }),
});
const { token, expires_at } = await res.json();
```

**New and optional:**

- `config.session_sliding_expiration = true` counts `session_lifetime` from a
  session's last use instead of its creation.
- `require "shakha/test_helpers"` for your own tests. See
  [testing.md](testing.md).

## 0.8 to 0.9

No breaking changes and no migration.

- Re-running `rails generate shakha:install` is now safe. It skips the
  migration, the initializer, and the middleware if they are already there.
- Apps that enable only GitHub no longer need Google credentials set.

## 0.7 to 0.8

No code changes. 0.8.0 is the first release on rubygems.org; if you installed
from git, switch your Gemfile to the released gem (`gem "shakha"`).

## 0.5 to 0.7

0.6.0 and 0.7.0 shipped a day apart; upgrade straight to 0.7 (or later).

**The callback redirects with a one-time code instead of the token.** The
frontend now has to swap `?code=` for the token with
`POST /auth/shakha/session/exchange` (see the snippet in the 1.0 section).

**The engine no longer adds middleware to your app.** API-only apps need
cookies for the OAuth round-trip. Re-run `rails generate shakha:install`, or
add this to `config/application.rb`:

```ruby
config.middleware.use ActionDispatch::Cookies
```

**`shakha_clients` is gone.** Users and sessions no longer belong to a client.
Add a migration to drop the table and its references:

```ruby
class RemoveShakhaClients < ActiveRecord::Migration[8.0]
  def change
    remove_reference :shakha_sessions, :client, foreign_key: { to_table: :shakha_clients }, index: true
    remove_reference :shakha_users, :client, foreign_key: { to_table: :shakha_clients }, index: true
    drop_table :shakha_clients do |t|
      t.string :name, null: false
      t.string :origin, null: false
      t.timestamps
      t.index :origin, unique: true
    end
    add_column :shakha_sessions, :exchange_code, :string
    add_column :shakha_sessions, :exchange_code_expires_at, :datetime
    add_index :shakha_sessions, :exchange_code, unique: true
  end
end
```

The last three lines add the columns the exchange code needs. Set
`config.app_name` if you want the sign-in page to show your app's name; it
used to show the client's name.
