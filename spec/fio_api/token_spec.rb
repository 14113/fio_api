require_relative '../spec_helper'

describe FioAPI::Token do
  let(:token) { 'a1B2c3' * 10 }

  it 'should strip whitespace around the token' do
    expect(FioAPI::List.new(token: " #{token}\n").token).to eq token
  end

  it 'should strip whitespace around the global token' do
    FioAPI.token = "#{token}\n"
    expect(FioAPI::Payment.new([]).token).to eq token
  end

  ['with space', "new\nline", 'slash/inside', 'query?x', 'percent%41'].each do |value|
    it "should reject #{value.inspect} without quoting it" do
      expect { FioAPI::List.new(token: value).token }.to raise_error(FioAPI::InvalidTokenError) do |error|
        expect(error.message).not_to include value
      end
    end
  end

  it 'should keep the token out of inspect and pp' do
    list = FioAPI::List.new(token: token)
    payment = FioAPI::Payment.new([FioAPI::Payments::Domestic.new(amount: 1)], token: token)

    [list, payment].each do |service|
      expect(service.inspect).to include('@token=[FILTERED]')
      expect(service.inspect + service.pretty_inspect).not_to include token
    end
    expect(payment.inspect).to include 'FioAPI::Payments::Domestic'
  end
end
