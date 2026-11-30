# Testing your app with Shakha

Shakha ships helpers for your app's own tests. They are not loaded by default:

```ruby
# test/test_helper.rb
require "shakha/test_helpers"

class ActionDispatch::IntegrationTest
  include Shakha::TestHelpers
end
```

With RSpec, include the module in request and system specs
(`config.include Shakha::TestHelpers, type: :request`) and add
`config.after { shakha_restore_providers }`; Minitest restores stubbed
providers after each test on its own.

None of the helpers talk to Google or GitHub.

## API and SPA backends: Bearer tokens

`shakha_sign_in` creates a session directly, skipping OAuth.
`shakha_auth_headers` turns a session (or a user) into an `Authorization`
header.

```ruby
test "GET /me returns the signed-in user" do
  user = Shakha::User.create!(provider: "google", uid: "1", email: "ada@example.com")

  get "/me", headers: shakha_auth_headers(user)

  assert_response :success
  assert_equal "ada@example.com", response.parsed_body["email"]
end

test "GET /me without a token is 401" do
  get "/me"
  assert_response :unauthorized
end
```

`shakha_sign_in(email: "ada@example.com")` creates the user too; any
`Shakha::User` attribute can be passed.

## Monoliths: the session cookie

Cookie sessions come from the OAuth callback, so integration tests run the real
round-trip against a stubbed provider. `shakha_complete_sign_in` does it in one
call and returns the new session:

```ruby
test "the dashboard needs a signed-in user" do
  get "/dashboard"
  assert_redirected_to %r{/auth/shakha}

  shakha_complete_sign_in(:google, email: "ada@example.com")

  get "/dashboard"
  assert_response :success
end
```

Pass `mount_path:` if the engine is not mounted at `/auth/shakha`, and
`return_to:` to check where the callback sends the user.

## System tests

`shakha_stub_provider` makes a provider's authorize URL point straight back at
Shakha's callback, so clicking a sign-in link in a browser completes the
sign-in without leaving your app:

```ruby
class SignInTest < ApplicationSystemTestCase
  include Shakha::TestHelpers

  test "signing in with Google" do
    shakha_stub_provider(:google, email: "ada@example.com", name: "Ada")

    visit "/auth/shakha"
    click_on "Continue with Google"

    assert_text "Ada"
  end
end
```

The stub takes `uid:`, `email:`, `name:`, and `picture:`. Pass a block to
limit it to part of a test:

```ruby
shakha_stub_provider(:github, uid: 42) do
  # ...
end
```

Stubs work for providers registered with `Shakha::Providers.register` too.

## Expired sessions

Sessions expire `session_lifetime` after `created_at` (or after `updated_at`
with `session_sliding_expiration`). Move those back to test expiry:

```ruby
session_record = shakha_sign_in
session_record.update_columns(created_at: 31.days.ago)

get "/me", headers: shakha_auth_headers(session_record)
assert_response :unauthorized
```
