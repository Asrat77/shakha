# Changelog

All notable changes to this project are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres
to [Semantic Versioning](https://semver.org/spec/v2.0.0.html). From 1.0.0, what
semver covers is listed in [docs/public-api.md](docs/public-api.md). Before 1.0.0,
minor versions could include breaking changes; these are called out below.

## [Unreleased]

## [1.0.0] — 2026-11-28

The stability contract: from here on, breaking changes wait for 2.0. See
[docs/upgrading.md](docs/upgrading.md) for the step from 0.9.

### Security
- `DELETE /sign_out` validates `return_to` like the OAuth flow does. It used to
  redirect to any URL (an open redirect on apps with pre-7.0 framework
  defaults, and a `500` on newer ones, even for `allowed_redirect_origins`).
- Patch Rails (8.1.4.1), rack, nokogiri, loofah, crass, rails-html-sanitizer,
  addressable, sqlite3, puma, and websocket-driver in the development and
  example lockfiles.
- Brakeman runs in CI next to bundler-audit.

### Fixed
- Cookie sessions now authenticate in host-app controllers and the engine's
  endpoints. `find_session_from_cookie` checked `respond_to?(:cookies)`, which
  is always false because `cookies` is private, so only Bearer tokens worked.
- Dependabot can update bundler dependencies again: the gemspec loads the
  version with `require_relative` instead of a regex it couldn't evaluate.

### Changed
- **Behavior change:** `authenticate!` redirects only browser page loads
  (`Accept` includes `text/html`, not XHR, not an API-only app or
  `ActionController::API` controller). `fetch()` with its default
  `Accept: */*`, curl, and other API clients now get
  `401 {"error":"Authentication required"}` instead of a 302.
- `authenticate!` redirects to the engine's actual mount point instead of
  always `/auth/shakha`.
- CI uses `actions/checkout@v7`.

### Added
- `docs/public-api.md`: what semver covers, and the deprecation policy.
- `docs/upgrading.md`: upgrade steps from 0.5 onward.
- `Shakha.deprecator`, registered as `Rails.application.deprecators[:shakha]`.
- `config.session_sliding_expiration` (default `false`): count
  `session_lifetime` from a session's last use instead of its creation.
- `Shakha::TestHelpers` (`require "shakha/test_helpers"`): `shakha_sign_in`,
  `shakha_auth_headers`, `shakha_stub_provider`, `shakha_complete_sign_in`,
  and `docs/testing.md`.
- `examples/rails-monolith`: a server-rendered app with its own tests, booted
  in CI.
- YARD docs on `Config`, `ControllerHelpers`, `Providers::Base`, and
  `TestHelpers`.

### Deprecated
- `config.redirect_token_delivery = :token` (the token in the redirect URL).
  It warns now and is removed in 2.0. Use the default `:exchange_code`.

## [0.9.0] — 2026-10-03

Developer experience and adoption.

### Added
- `ActiveSupport::Notifications` events: `shakha.sign_in`, `shakha.auth_failure`,
  and `shakha.sign_out`, documented in `docs/instrumentation.md`.
- `Shakha::Providers.register(name, klass)` for third-party providers, plus a
  provider-writing guide (`docs/providers.md`) with a worked GitLab example.
- `GET /sessions` lists the current user's active sessions (flagging the
  requesting one) and `DELETE /sessions/:id` revokes one of them.
  `Shakha::Session.for(user)` returns a user's active sessions newest first.
- Installer `--providers=google,github` option; the initializer only includes
  the chosen providers.
- `examples/rails-api-react`: a runnable Rails API + Vite/React demo, booted in CI.

### Changed
- Re-running `rails generate shakha:install` no longer creates a second
  migration, overwrites an existing initializer, or re-adds the cookie
  middleware.
- Configuration validation now requires credentials only for enabled built-in
  providers. A GitHub-only app no longer needs `GOOGLE_CLIENT_ID`.

## [0.8.0] — 2026-07-27

First public release of the reworked gem.

### Added
- Rewritten README, `CHANGELOG.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`,
  issue/PR templates, and Dependabot.

### Changed
- Gemspec: accurate summary/description, GitHub homepage, `source_code_uri` /
  `changelog_uri` / `bug_tracker_uri`, `rubygems_mfa_required`, and an explicit
  packaged-file manifest.
- Removed superseded planning directories from the repo (kept in git history).

## [0.7.0] — 2026-07-26

Security hardening. Several changes are breaking; there are no production
installs of the intermediate 0.6.0 to migrate.

### Security
- Verify the Google ID token: the OIDC `nonce` is now threaded through the
  authorize step and checked on callback, and the `iss`, `aud`, and `exp` claims
  are validated. The `aud` check rejects tokens minted for other clients.
- Deliver the session token via a single-use, 60-second exchange code by default
  instead of placing it in the redirect URL, where it could leak into history,
  `Referer` headers, and logs.
- Validate `return_to` against the app origin and `allowed_redirect_origins`
  before it is stored, closing an open-redirect path in the OAuth flow.
- Run `bundler-audit` in CI; raise the `jwt` floor to `>= 2.10.3` and patch
  `rails-html-sanitizer`, `json`, and `concurrent-ruby`.
- Add `SECURITY.md` with a private disclosure process and threat model.

### Changed
- **Breaking:** the OAuth callback now redirects with `?code=` (a one-time
  exchange code). Set `config.redirect_token_delivery = :token` to restore the
  previous `?token=` behavior for one release.
- **Breaking:** removed the `shakha_clients` table and the `Shakha::Client`
  model. Users and sessions no longer belong to a client. The sign-in page shows
  `config.app_name` (default `"Shakha"`).
- Returning users' `email`/`name`/`picture` are refreshed on each sign-in.
- The OAuth `redirect_uri` is derived from the engine's actual mount point, so
  Shakha works when mounted anywhere.
- An unknown or disabled provider returns `404` instead of raising a `500`.

### Added
- `config.redirect_token_delivery`, `config.app_name`.
- `POST /auth/shakha/session/exchange` — swap a one-time code for the token.
- The install generator injects `ActionDispatch::Cookies` into API-only hosts.

## [0.6.0] — 2026-07-26

### Added
- A real test suite: an in-process dummy Rails app harness with full coverage of
  the OAuth flow, session/bearer auth, providers, PKCE, models, and the
  generator. Previously the suite could not load.
- GitHub Actions CI across Ruby 3.1–3.4 × Rails 7.1/8.0/8.1, plus RuboCop
  (`rubocop-rails-omakase`).

### Fixed
- PKCE code verifier no longer carries base64 padding (`SecureRandom.urlsafe_base64`
  takes `padding` positionally, so `padding: false` had passed a truthy hash).
- The OAuth callback no longer trips Rails' open-redirect protection.
- The install generator injects into `ApplicationController` using the
  generator's `destination_root` rather than a CWD-relative path.

### Changed
- **Breaking (API-mode hosts):** the engine no longer force-inserts cookie and
  session middleware into the host app. Re-run `rails generate shakha:install`,
  or add `ActionDispatch::Cookies` to your middleware stack.

## [0.5.0] — 2026-05-20
- End-to-end verification of the SPA flow in a Rails 8.1 API app; runtime fixes
  found during that testing; API-mode cookie/session compatibility.

## [0.3.0] — 2026-05-19
- Multi-provider system (Google and GitHub) wired into the engine; simplified
  provider-scoped URLs; `rails generate shakha:install` generator.

## [0.2.0] — 2026-05-19
- Rework toward an SPA-first broker: fixed six fatal bugs and several security
  issues; rewrote the auth flow and controllers; simplified models and config;
  removed the JWT/JWKS/OIDC and pairwise-subject service infrastructure.

## [0.1.0] — 2026-05
- Initial prototype: Google OAuth broker with PKCE, database sessions, and a
  sign-in page.

[Unreleased]: https://github.com/Asrat77/shakha/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/Asrat77/shakha/compare/v0.9.0...v1.0.0
[0.9.0]: https://github.com/Asrat77/shakha/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/Asrat77/shakha/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/Asrat77/shakha/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/Asrat77/shakha/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/Asrat77/shakha/compare/v0.3.0...v0.5.0
[0.3.0]: https://github.com/Asrat77/shakha/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/Asrat77/shakha/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/Asrat77/shakha/releases/tag/v0.1.0
