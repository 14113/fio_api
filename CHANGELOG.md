# Changelog

## 0.1.0

### Breaking changes

- `FioAPI::List` raises `FioAPI::ResponseError` when the bank responds with an HTTP error. Until now the result looked like an account without transactions. HTTP 409 (too frequent requests), 413 (too many transactions) and 422 (transactions older than 90 days that are not unlocked) have their own subclasses `FioAPI::RateLimitError`, `FioAPI::TooManyTransactionsError` and `FioAPI::HistoryLockedError`.
- HTTP errors with an HTML or text body used to raise `FioAPI::InvalidJsonResponse`. They now raise `FioAPI::ResponseError` as well. If you rescue `InvalidJsonResponse`, rescue `FioAPI::Error` instead, which covers both.
- A missing token raises `FioAPI::MissingTokenError` instead of `NameError`, and `FioAPI.token` returns `nil` when it was not set.
- Invalid JSON in a successful response raises `FioAPI::InvalidJsonResponse` instead of `JSON::ParserError`.
- A failed import reports the actual HTTP status in `error_code`, which used to be always 500.
- Library files moved from `lib/base` to `lib/fio_api`. This only matters if you require them directly instead of `fio_api`.
- Ruby 3.3 or newer is required.

### Deprecated

- `Hash#try_path` and `NilClass#try_path`, which the gem added to every application, print a warning once per process and will be removed in a future version. Use `dig`.

### Added

- `FioAPI::List.new(token: "...")` and `FioAPI::Payment.new(payments, token: "...")` use their own token, so one process can work with more accounts.
- `FioAPI::Payment#accepted?` is also true for imports that the bank accepted with a warning.
- The import status has `status`, `id_instructions` and `sums` by currency.

### Fixed

- An import in more than one currency raised `TypeError` although the bank had accepted it. `sum_credit` and `sum_debet` are `nil` in that case, use `sums`.
- An import raised `NoMethodError` when the bank returned an HTML page.
- An import result without an error code was considered a success.

## 0.0.12

- Payments no longer raise `NameError` in applications that had not loaded Nokogiri themselves.

Older versions are described in [GitHub releases](https://github.com/14113/fio_api/releases).
