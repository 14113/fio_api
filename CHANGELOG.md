# Changelog

## 0.1.1

### Security

- An exception message could contain the API token. This happened when `by_date_range` got a `Time` instead of a `Date`, or when the token had a trailing newline, e.g. after reading it from a file. Tokens are now stripped of surrounding whitespace, a token with characters that can not be used in a URL raises `FioAPI::InvalidTokenError`, and request parameters are formatted and escaped. If a URL still can not be built, `FioAPI::InvalidRequestError` is raised without the original error.
- `inspect` of `FioAPI::List` and `FioAPI::Payment` no longer shows the token.
- Redirects are no longer followed. A redirect could send the payment XML to another host. A redirect response is now treated like an HTTP error.
- The uploaded payment XML is deleted right after the request instead of staying in a temporary file until garbage collection.
- `FioAPI::InvalidJsonResponse` no longer contains the response body, which could hold account data.
- The minimum HTTParty version is 0.24, which fixes known vulnerabilities. They could not be exploited through this gem.

### Fixed

- A malformed import response raised `NameError` unless `multi_xml` had been loaded before. It now gives a result that is not `accepted?`.
- `success?` and `accepted?` require a numeric error code and a matching status, so a result such as code 0 with status `fatal` is no longer a success.
- A successful listing response without a statement, e.g. XML, raises `FioAPI::InvalidJsonResponse` instead of looking like an empty statement or raising `TypeError`.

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
