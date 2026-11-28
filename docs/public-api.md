# Public API and stability contract

From 1.0.0, Shakha follows [Semantic Versioning](https://semver.org). This page
lists exactly what that promise covers. If something is listed here, a 1.x
release will not remove it or change its behavior in a way that breaks a
working app. If something is not listed here, it is internal and may change in
any release.

## Covered by semver

### Configuration

Every option set through `Shakha.setup { |config| ... }`, with the defaults in
the [configuration reference](../README.md#configuration-reference):

`app_origin`, `app_name`, `google_client_id`, `google_client_secret`,
`github_client_id`, `github_client_secret`, `providers`,
`allowed_redirect_origins`, `redirect_token_delivery`, `session_lifetime`,
`session_sliding_expiration`, `rate_limiting_enabled`.

Also `Shakha.setup`, `Shakha.config`, and `Shakha.deprecator`.

A new option may be added in a minor release. Its default keeps the earlier
behavior.

### Controller helpers

`include Shakha::ControllerHelpers` gives a controller these methods, also
available in views as helpers:

| Method | Returns |
|---|---|
| `current_session` | The `Shakha::Session` from the encrypted cookie or the `Authorization: Bearer` header, or `nil` |
| `current_user` | `current_session.user`, or `nil` |
| `signed_in?` | Whether there is a current session |
| `authenticate!` | Nothing when signed in. Otherwise a redirect to the sign-in page for browser page loads, and `401 {"error":"Authentication required"}` for everything else |

`authenticate!` treats a request as a browser page load when the app is not
`api_only`, the controller is not an `ActionController::API`, the request is
neither XHR nor JSON-formatted, and its `Accept` header includes `text/html`.

Other methods the module defines (`find_session_from_cookie`,
`shakha_write_session_cookie`, and so on) are internal.

### Routes

All paths are relative to where the host app mounts `Shakha::Engine`. The
paths, methods, status codes, and JSON keys below are covered. New keys may be
added to a JSON response in a minor release.

| Method | Path | Success | Failure |
|---|---|---|---|
| GET | `/` | Sign-in page (HTML) | |
| GET | `/:provider` | 302 to the provider | 404 `{"error"}` for an unknown provider |
| GET | `/:provider/callback` | 302 to `return_to` with `?code=` (or `?token=&expires_at=` with the deprecated `:token` delivery) | 302 to `return_to` with `?error=`, or 401 `{"error"}` for JSON requests |
| POST | `/session/exchange` | `{"token", "expires_at"}` | 401 `{"error"}` |
| GET | `/session` | `{"user": {"id", "email", "name", "picture", "provider"}, "session": {"expires_at"}}` | 401 `{"error"}` |
| GET | `/session/check` | `{"status": "active"}` | 401 `{"status": "expired"}` |
| GET | `/sessions` | `{"sessions": [{"id", "ip_address", "user_agent", "created_at", "current"}]}` | 401 `{"error"}` |
| DELETE | `/sessions/:id` | `{"status": "revoked"}` | 401 or 404 `{"error"}` |
| DELETE | `/sign_out` | `{"status": "signed_out"}` (JSON) or 302 to `return_to` | |

The session cookie is named `shakha_session_token`. It is encrypted,
`HttpOnly`, and `SameSite=Lax`, and its value is internal.

### Models

- `Shakha::User`: the attributes `id`, `provider`, `uid`, `email`, `name`,
  `picture`, `created_at`, `updated_at`.
- `Shakha::Session`: the attributes `id`, `user`, `token`, `ip_address`,
  `user_agent`, `created_at`; the methods `expires_at`, `expired?`, and
  `destroy` (revocation); the scope `active`; and `Shakha::Session.for(user)`.

The tables these models use come from the generated migration. A 1.x release
that needs a schema change ships a generator for the new migration and says so
in the CHANGELOG.

### Providers

- The `Shakha::Providers::Base` contract: `authorize_url(state:,
  code_challenge:, redirect_uri:, nonce:)`, `exchange_code(code:,
  code_verifier:, redirect_uri:)`, `identity_from_response(token_response,
  expected_nonce:)`, `provider_name`, and `scopes`. See
  [providers.md](providers.md).
- The identity hash keys: `uid`, `email`, `name`, `picture`.
- `Shakha::Providers.register(name, klass)`, `.registered`, and `.resolve(name)`.
- The built-in providers `:google` and `:github`.
- The errors `Shakha::OAuthError`, `Shakha::PKCEError`,
  `Shakha::ConfigurationError`, and `Shakha::ProviderNotFound`.

### Instrumentation

The `shakha.sign_in`, `shakha.sign_out`, and `shakha.auth_failure` events and
their payload keys. See [instrumentation.md](instrumentation.md). New events and
new payload keys may be added in a minor release.

### Generator

`rails generate shakha:install` and its `--providers` option.

### Test helpers

`require "shakha/test_helpers"` and the `Shakha::TestHelpers` methods
`shakha_sign_in`, `shakha_auth_headers`, `shakha_stub_provider`,
`shakha_restore_providers`, and `shakha_complete_sign_in`. See
[testing.md](testing.md).

## Not covered

Everything else, including:

- `Shakha::PKCEMixin`, `Shakha::RateLimiter`, `Shakha::ErrorHandler`,
  `Shakha::ConfigValidator`, `Shakha::ApplicationController`, and the engine's
  controller classes;
- `Shakha::Providers::PROVIDER_MAP` and `Shakha::Providers.reset!`;
- the PKCE cookie and its contents;
- the HTML and CSS of the built-in sign-in and error pages;
- log messages, and the wording of `error` strings in JSON responses (the keys
  and status codes are covered; the messages are not);
- the exchange code's format and the exact rate-limit thresholds.

Code marked `# @api private` is internal even if Ruby lets you call it.

## Deprecation policy

- A feature is deprecated in a minor release. From then on, using it warns
  through `Shakha.deprecator`, the CHANGELOG lists it under **Deprecated**, and
  the docs name the replacement.
- It keeps working for at least one more minor release, and is removed only in
  the next major release.
- `Shakha.deprecator` is registered as `Rails.application.deprecators[:shakha]`,
  so `config.active_support.deprecation` and
  `config.active_support.disallowed_deprecation` apply to it like they do to
  Rails' own deprecations. Set them to `:raise` in your test environment to
  find deprecated calls before you upgrade.
- Security fixes are the one exception. If keeping a behavior would leave
  users exposed, a minor or patch release may change it, with a CHANGELOG
  entry under **Security** that says what to do.

Currently deprecated:

| Feature | Since | Removed in | Use instead |
|---|---|---|---|
| `config.redirect_token_delivery = :token` | 1.0.0 | 2.0.0 | The default `:exchange_code` and `POST /session/exchange` |

## Supported Ruby and Rails versions

Shakha 1.x supports the Ruby and Rails versions tested in CI (Ruby 3.1 and
later, Rails 7.1 and later). Dropping a Ruby or Rails version that has reached
its upstream end of life happens in a minor release and is noted in the
CHANGELOG.
