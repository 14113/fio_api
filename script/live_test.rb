#!/usr/bin/env ruby

# Checks the gem against the real Fio API before a release.
#
#   FIO_TOKEN=... bundle exec ruby script/live_test.rb
#
# Use a token made only for this test, with the right to read the account only. The script moves the
# token's download marker, which from_last_fetch uses, so other software using the same token would
# miss or repeat transactions. It does not import payments.
#
# The bank allows one request per token every 30 seconds, so the script waits between requests and
# takes about four minutes. It prints no names, account numbers or amounts.

$LOAD_PATH.unshift File.expand_path('../lib', __dir__)
require 'date'
require 'fio_api'

class LiveTest
  # Fio API allows one request per token every 30 seconds
  PAUSE = 35

  def initialize(token)
    @token = token
    @failures = 0
    FioAPI.token = token
  end

  def run
    puts "fio_api #{FioAPI::VERSION}, Ruby #{RUBY_VERSION}"
    check_recent_transactions
    check_rate_limit
    check_invalid_token
    %i[
      check_old_transactions check_set_last_fetch_date check_from_last_fetch
      check_set_last_fetch_id check_nothing_after_last_fetch_id check_unknown_last_fetch_id
    ].each do |check|
      wait
      send(check)
    end
    puts @failures.zero? ? 'All checks passed' : "#{@failures} check(s) failed"
    @failures.zero?
  end

  private

  def check_recent_transactions
    list = FioAPI::List.new
    list.by_date_range(Date.today - 30, Date.today)
    currency = list.response.account&.currency
    transactions = list.response.transactions
    @last_transaction_id = transactions.last&.transaction_id

    report '1. Transactions of the last 30 days', !currency.nil? && complete?(transactions),
           "#{transactions.size} transactions, account currency #{currency.inspect}, all with id, date and amount: #{complete?(transactions)}"
  rescue StandardError => e
    report '1. Transactions of the last 30 days', false, describe(e)
  end

  def check_rate_limit
    FioAPI::List.new.by_date_range(Date.today - 1, Date.today)
    report '2. Second request within 30 seconds', false, 'returned transactions instead of raising FioAPI::RateLimitError'
  rescue StandardError => e
    report '2. Second request within 30 seconds', e.is_a?(FioAPI::RateLimitError), describe(e)
  end

  def check_invalid_token
    FioAPI::List.new(token: '0' * 64).by_date_range(Date.today - 1, Date.today)
    report '3. Invalid token', false, 'returned transactions instead of raising FioAPI::ResponseError'
  rescue StandardError => e
    report '3. Invalid token', e.instance_of?(FioAPI::ResponseError), describe(e)
  end

  def check_old_transactions
    FioAPI::List.new.by_date_range(Date.today - 120, Date.today - 110)
    report '4. Transactions older than 90 days', true,
           'returned transactions, so the history is unlocked for this token and HistoryLockedError could not be checked'
  rescue StandardError => e
    report '4. Transactions older than 90 days', e.is_a?(FioAPI::HistoryLockedError), describe(e)
  end

  def check_set_last_fetch_date
    list = FioAPI::List.new
    list.set_last_fetch_date(Date.today - 30)
    report '5. Set the marker to a date', true, describe_response(list.request)
  rescue StandardError => e
    report '5. Set the marker to a date', false, "#{describe(e)}; #{describe_response(list&.request)}"
  end

  def check_from_last_fetch
    list = FioAPI::List.new
    transactions = list.from_last_fetch.transactions
    report '6. Transactions since the marker', complete?(transactions),
           "#{transactions.size} transactions, all with id, date and amount: #{complete?(transactions)}"
  rescue StandardError => e
    report '6. Transactions since the marker', false, describe(e)
  end

  def check_set_last_fetch_id
    return skip('7. Set the marker to a transaction id', 'no transaction in the last 30 days') unless @last_transaction_id

    list = FioAPI::List.new
    list.set_last_fetch_id(@last_transaction_id)
    report '7. Set the marker to the latest transaction id', true, describe_response(list.request)
  rescue StandardError => e
    @last_transaction_id = nil
    report '7. Set the marker to the latest transaction id', false, "#{describe(e)}; #{describe_response(list&.request)}"
  end

  def check_nothing_after_last_fetch_id
    return skip('8. Transactions after the latest one', 'the marker was not set to a transaction id') unless @last_transaction_id

    count = FioAPI::List.new.from_last_fetch.transactions.size
    report '8. Transactions after the latest one', count.zero?,
           count.zero? ? 'none' : "#{count} transactions, unless they arrived during the test the marker was not set"
  rescue StandardError => e
    report '8. Transactions after the latest one', false, describe(e)
  end

  def check_unknown_last_fetch_id
    FioAPI::List.new.set_last_fetch_id(1)
    report '9. Set the marker to an unknown transaction id', false, 'succeeded instead of raising FioAPI::ResponseError'
  rescue StandardError => e
    passed = e.instance_of?(FioAPI::ResponseError) && !e.error_code.nil?
    report '9. Set the marker to an unknown transaction id', passed, describe(e)
  end

  def wait
    puts "Waiting #{PAUSE} seconds for the rate limit..."
    sleep PAUSE
  end

  def complete?(transactions)
    transactions.all? { |transaction| transaction.transaction_id && transaction.date && transaction.amount }
  end

  # Shows what the bank sent, so that an unexpected response to setting the marker can be handled
  def describe_response(response)
    return 'no response' unless response

    body = response.body.to_s
    details = "HTTP #{response.code}, content type #{response.headers['content-type'].inspect}, body #{body.bytesize} bytes"
    body.empty? ? details : "#{details}: #{body[0, 200].inspect}"
  end

  def describe(error)
    details = [error.class.name]
    details << "HTTP #{error.http_status}" << "bank error code #{error.error_code.inspect}" if error.is_a?(FioAPI::ResponseError)
    details << error.message
    details.join(', ')
  end

  def skip(name, reason)
    puts "SKIP #{name}: #{reason}"
  end

  def report(name, passed, details)
    @failures += 1 unless passed
    puts "#{passed ? 'OK  ' : 'FAIL'} #{name}: #{details.to_s.gsub(@token, '[token]')}"
  end
end

token = ENV.fetch('FIO_TOKEN', '').strip
abort 'Set FIO_TOKEN to a Fio API token made only for this test' if token.empty?

exit LiveTest.new(token).run
