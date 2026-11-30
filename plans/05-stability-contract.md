# Phase 5 — v1.0.0: Stability contract

Ships as **v1.0.0**. Read `00-execution-guide.md` first; its ground rules apply
(one commit per task, suite and RuboCop green after every task, version bump only
in the last task). Commits carry no Co-Authored-By trailer.

This phase turns the ROADMAP "Milestone 5" bullets into tasks, and folds in every
open item found on master at the start of the phase:

- `authenticate!` redirects `fetch()` calls that do not send
  `Accept: application/json`. Browsers' `fetch` sends `*/*`, which Rails resolves
  to an HTML-compatible format, so API-only apps get a 302 to the sign-in page
  instead of a 401. The React example works around it with
  `defaults: { format: :json }` on its routes.
- `authenticate!` hardcodes `/auth/shakha` in its redirect, so an engine mounted
  elsewhere sends users to a 404.
- Dependabot's bundler updates fail on every run: the gemspec reads the version
  with a regex over `version.rb`, which Dependabot's sandboxed gemspec loader
  cannot evaluate (`undefined method '[]' for nil`).
- Dependabot PR #1 (actions/checkout v4 → v7) is still open.
- Cookie sessions never authenticate in controllers: `find_session_from_cookie`
  guards with `respond_to?(:cookies)`, but `cookies` is a private method in
  Action Controller, so the guard is always false. Only Bearer tokens work, which
  breaks the monolith flow (found while writing Task 5.7's tests).
- The CI `audit` job fails on master: new advisories against the locked
  Rails, rack, nokogiri, and others.
- Milestones 2 and 3 left two items undone: Brakeman in CI, and YARD docs on
  the public classes. Brakeman then found an open redirect in sign-out.
- Milestone 4 left three items undone: optional sliding session expiration, the
  `rails-monolith` example app, and the "testing your app with Shakha" guide.

## Task 5.1 — This plan

Add this file.

## Task 5.2 — `authenticate!` returns 401 to non-browser requests

`ControllerHelpers#authenticate!` redirects only when the request is a browser
page navigation; everything else gets
`401 {"error":"Authentication required"}`. A request is a browser navigation when
all of these hold:

- the host app is not `config.api_only`, and the controller is not an
  `ActionController::API`;
- the request is not XHR (`X-Requested-With: XMLHttpRequest`);
- the `Accept` header explicitly includes `text/html`.

So `fetch()` with its default `*/*`, curl, and clients that send no `Accept`
header all get a 401. The redirect target comes from the engine's mounted route
helper (`shakha.root_path`) instead of the hardcoded path.

Tests: `*/*` → 401; no `Accept` → 401; XHR with `text/html` → 401; browser
`Accept` → 302 to the mount point; an `ActionController::API` host controller →
401 even with a browser `Accept`. Drop the `defaults: { format: :json }`
workaround from the React example's `/me` route and keep its CI check
(`curl` → 401) passing.

## Task 5.3 — Load the gem version with `require_relative`

`shakha.gemspec` uses `require_relative "lib/shakha/version"` and
`Shakha::VERSION`, the pattern Dependabot and `bundle gem` expect.

## Task 5.4 — Bump actions/checkout to v7

Supersedes Dependabot PR #1. Every `actions/checkout@v4` in `ci.yml` becomes
`@v7`.

## Task 5.5 — `Shakha.deprecator` and the deprecation of `redirect_token_delivery = :token`

- `Shakha.deprecator` returns an `ActiveSupport::Deprecation` for horizon
  `"2.0"`, registered with `Rails.application.deprecators` so host apps control
  its behavior like Rails' own deprecations.
- `redirect_token_delivery = :token` (the token in the redirect URL) has been the
  non-default escape hatch since 0.7.0. Assigning it warns through the deprecator;
  it is removed in 2.0.
- Generator template and README mark it deprecated.

## Task 5.6 — Read the session cookie in host controllers

Check `respond_to?(:cookies, true)`. Integration test: after the OAuth callback,
the cookie alone authenticates a host controller, `GET /session`, and sign-out.

## Task 5.7 — Optional sliding session expiration

`config.session_sliding_expiration` (default `false`). When `true`:

- a session's expiry is measured from its last use (`updated_at`) instead of its
  creation (`created_at`);
- an authenticated request touches the session at most once per minute
  (`Session::SLIDING_TOUCH_INTERVAL`), so idle sessions still expire and busy ones
  do not write on every request;
- when the session came from the cookie, the cookie's `expires` is refreshed
  with it;
- `expires_at` in `GET /session` and the exchange response reflect the new anchor.

No migration: `updated_at` already exists. Off by default, so behavior is
unchanged for existing installs.

## Task 5.8 — Test helpers for host apps, and the testing guide

`require "shakha/test_helpers"` gives `Shakha::TestHelpers`:

- `shakha_sign_in(user = nil, **user_attributes)` creates a user (unless given)
  and a session, and returns the session record;
- `shakha_auth_headers(session_or_user)` returns
  `{ "Authorization" => "Bearer <token>" }`;
- `shakha_stub_provider(name, uid:, email:, name:, picture:)` replaces a
  provider's network calls so a full authorize → callback round-trip runs
  without WebMock fixtures.

`docs/testing.md` covers request tests with Bearer headers, system tests with the
cookie, and the provider stub.

## Task 5.9 — `examples/rails-monolith`

A minimal full-stack Rails app (no JS build): an ERB home page with sign-in
links, a `before_action :authenticate!` dashboard, and a sign-out button. CI
boots it and checks: an unauthenticated browser `GET /dashboard` is a 302 to
`/auth/shakha`, and `fetch`-style `GET /dashboard` (`Accept: */*`) is a 401.

## Task 5.10 — Public API and semver contract

`docs/public-api.md` lists exactly what semver covers in 1.x — configuration
options, controller helpers, routes and their JSON shapes, the provider
contract, `Shakha::Providers.register`, instrumentation events and payload keys,
`Shakha::Session.for` / `#expires_at`, the test helpers, the generator and its
options — and what it does not (anything else, including `Shakha::PKCEMixin`,
`RateLimiter`, `ErrorHandler`, `ConfigValidator`, the database schema beyond the
generated migration). It also states the deprecation policy: a deprecated
feature warns through `Shakha.deprecator` for at least one minor release and is
removed only in the next major. Internal modules get `# @api private`.

## Task 5.11 — Upgrade guide

`docs/upgrading.md`: 0.5 → 0.7 (exchange code, middleware, clients table),
0.7 → 0.8, 0.8 → 0.9, 0.9 → 1.0 (`authenticate!` status change, deprecations).

## Task 5.12 — Sanitize sign-out's `return_to`

Found by Brakeman (Task 5.14). `DELETE /sign_out` redirected to
`params[:return_to]` unchecked: an open redirect on apps with pre-7.0 defaults,
and a 500 (`OpenRedirectError`) on newer ones, including for origins in
`allowed_redirect_origins`. Run it through the same `sanitize_return_to` the
OAuth flow uses.

## Task 5.13 — Patch vulnerable dependencies

`bundler-audit` (the CI `audit` job) fails on master against advisories
published since 0.9.0: Rails 8.1.3.1, rack, nokogiri, loofah, crass,
rails-html-sanitizer, addressable, sqlite3, puma. Conservative
`bundle update` of the root and both example lockfiles; no Gemfile changes.

## Task 5.14 — Brakeman in CI

ROADMAP Milestone 2 asked for Brakeman next to bundler-audit; only
bundler-audit landed. Add `brakeman` as a development gem and a CI job running
`brakeman --force`. Its Ruby-version check reads `.ruby-version` (the
maintainer's local Ruby, not something the gem ships), so that one warning is
recorded in `.brakeman.ignore` with a note.

## Task 5.15 — API docs on the public classes

ROADMAP Milestone 3 asked for YARD docs on `ControllerHelpers`, `Config`, and
`Providers::Base`; they were never written. Add YARD comments (`@return`,
`@param`, `@raise`) to those three and to `Shakha::TestHelpers`, matching
`docs/public-api.md`. No `yard` gem dependency: rubydoc.info renders them.

## Task 5.16 — Ship v1.0.0

Version bump, CHANGELOG entry, README links to the new docs, ROADMAP checkboxes,
SECURITY.md supported versions, suite and RuboCop green, `gem build` clean.
Stop and hand `gem push` and real-credential testing to the user, with draft
announcement posts for the channels named in ROADMAP (do not post).
