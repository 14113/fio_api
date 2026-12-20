#!/usr/bin/env ruby

# Checks the gem against the real Fio API before a release.
#
#   FIO_TOKEN=... bundle exec ruby script/live_test.rb
#
# It only downloads transactions for given periods, which changes nothing in the account. It does not
# call from_last_fetch, which moves the download marker, and it does not import payments.
#
# Use a separate token that can only read the account. The bank allows one request per token every
# 30 seconds, so other software using the same token could be refused while the script runs.
# The script takes about a minute and prints no names, account numbers or amounts.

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
    puts "Waiting #{PAUSE} seconds for the rate limit..."
    sleep PAUSE
    check_old_transactions
    puts @failures.zero? ? 'All checks passed' : "#{@failures} check(s) failed"
    @failures.zero?
  end

  private

  def check_recent_transactions
    list = FioAPI::List.new
    list.by_date_range(Date.today - 30, Date.today)
    currency = list.response.account&.currency
    transactions = list.response.transactions
    complete = transactions.all? { |transaction| transaction.transaction_id && transaction.date && transaction.amount }

    report '1. Transactions of the last 30 days', !currency.nil? && complete,
           "#{transactions.size} transactions, account currency #{currency.inspect}, all with id, date and amount: #{complete}"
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

  def describe(error)
    details = [error.class.name]
    details << "HTTP #{error.http_status}" << "bank error code #{error.error_code.inspect}" if error.is_a?(FioAPI::ResponseError)
    details << error.message
    details.join(', ')
  end

  def report(name, passed, details)
    @failures += 1 unless passed
    puts "#{passed ? 'OK  ' : 'FAIL'} #{name}: #{details.to_s.gsub(@token, '[token]')}"
  end
end

token = ENV.fetch('FIO_TOKEN', '').strip
abort 'Set FIO_TOKEN to a Fio API token that can only read the account' if token.empty?

exit LiveTest.new(token).run
