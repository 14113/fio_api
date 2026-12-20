require_relative '../spec_helper'

describe FioAPI::List do
  before(:each) do
    @list = FioAPI::List.new
  end

  it 'should set request with uri for date range' do
    date_from = Date.new(2011, 1, 1)
    date_to = Date.new(2012, 11, 25)
    url = "https://fioapi.fio.cz/v1/rest/periods/#{FioAPI.token}/#{date_from}/#{date_to}/transactions.json"
    VCR.use_cassette 'by_date_range', erb: true do
      list = @list.by_date_range(date_from, date_to)
      expect(list.request.uri.to_s).to eq url
      expect(list.transactions.length).to eq 1
    end
  end

  it 'should raise the error sent by the bank when the listing does not exist' do
    year = 2012
    id = '12345'
    url = "https://fioapi.fio.cz/v1/rest/by-id/#{FioAPI.token}/#{year}/#{id}/transactions.json"
    VCR.use_cassette 'by_listing_id_and_year', erb: true do
      expect { @list.by_listing_id_and_year(id, year) }.to raise_error(FioAPI::ResponseError, 'Výpis neexistuje (HTTP 500)') do |error|
        expect(error).to have_attributes(http_status: 500, error_code: 21)
      end
      expect(@list.request.request.uri.to_s).to eq url
    end
  end

  it 'should raise an error when the bank refuses a request sent too early' do
    url = "https://fioapi.fio.cz/v1/rest/last/#{FioAPI.token}/transactions.json"
    VCR.use_cassette 'from_last_fetch', erb: true do
      expect { @list.from_last_fetch }.to raise_error(FioAPI::RateLimitError) do |error|
        expect(error).to have_attributes(http_status: 409, error_code: nil)
      end
      expect(@list.request.request.uri.to_s).to eq url
    end
  end

  it 'should raise the error sent by the bank when the last fetch id can not be set' do
    id = '12345'
    url = "https://fioapi.fio.cz/v1/rest/set-last-id/#{FioAPI.token}/#{id}/"
    VCR.use_cassette 'set_last_fetch_id', erb: true do
      expect { @list.set_last_fetch_id(id) }.to raise_error(FioAPI::ResponseError, /pohybID 12345 na Vašem účtu neexistuje/) do |error|
        expect(error).to have_attributes(http_status: 500, error_code: 31)
      end
      expect(@list.request.request.uri.to_s).to eq url
    end
  end

  it 'should set request with uri to set last date' do
    date = Date.new(2012, 11, 25)
    url = "https://fioapi.fio.cz/v1/rest/set-last-date/#{FioAPI.token}/#{date}/"
    VCR.use_cassette 'set_last_fetch_date', erb: true do
      list = @list.set_last_fetch_date(date)
      expect(list.request.uri.to_s).to eq url
      expect(list.transactions.length).to eq 0
    end
  end

  context 'with a stubbed response' do
    def stub_bank(token: FioAPI.token, **response)
      stub_request(:get, "https://fioapi.fio.cz/v1/rest/last/#{token}/transactions.json").to_return(**response)
    end

    let(:json) { { 'Content-Type' => 'application/json;charset=UTF-8' } }
    let(:empty_listing) { '{"accountStatement":{"info":{"iban":"CZ2820100000001111111111"},"transactionList":{"transaction":[]}}}' }

    it 'should return an empty list when there are no new transactions' do
      stub_bank(status: 200, body: empty_listing, headers: json)

      expect(@list.from_last_fetch.transactions).to eq []
      expect(@list.response.account.iban).to eq 'CZ2820100000001111111111'
    end

    {
      404 => FioAPI::ResponseError,
      409 => FioAPI::RateLimitError,
      413 => FioAPI::TooManyTransactionsError,
      422 => FioAPI::HistoryLockedError,
      500 => FioAPI::ResponseError,
      503 => FioAPI::ResponseError
    }.each do |status, error_class|
      it "should raise #{error_class} for HTTP #{status}" do
        stub_bank(status: status, body: '<html><body>Error</body></html>', headers: { 'Content-Type' => 'text/html' })

        expect { @list.from_last_fetch }.to raise_error(FioAPI::Error) do |error|
          expect(error).to be_an_instance_of(error_class)
          expect(error.http_status).to eq status
        end
      end
    end

    it 'should not expose the token in the error' do
      stub_bank(status: 500, body: '')

      expect { @list.from_last_fetch }.to raise_error(FioAPI::ResponseError) do |error|
        expect(error.full_message + error.inspect).not_to include FioAPI.token
      end
    end

    it 'should not keep the previous response after an error' do
      stub_bank(status: 200, body: empty_listing, headers: json)
      @list.from_last_fetch
      stub_bank(status: 409)

      expect { @list.from_last_fetch }.to raise_error(FioAPI::RateLimitError)
      expect(@list.response).to be_nil
    end

    it 'should raise InvalidJsonResponse when a successful response is not valid JSON' do
      stub_bank(status: 200, body: '{"accountStatement":', headers: json)
      expect { @list.from_last_fetch }.to raise_error(FioAPI::InvalidJsonResponse)

      stub_bank(status: 200, body: '[]', headers: json)
      expect { @list.from_last_fetch }.to raise_error(FioAPI::InvalidJsonResponse)

      stub_bank(status: 200, body: '<html></html>', headers: { 'Content-Type' => 'text/html' })
      expect { @list.from_last_fetch }.to raise_error(FioAPI::InvalidJsonResponse)
    end

    it 'should raise InvalidJsonResponse without the body when a successful response has no statement' do
      stub_bank(status: 200, body: '<response><result><errorCode>0</errorCode></result></response>', headers: { 'Content-Type' => 'text/xml' })
      expect { @list.from_last_fetch }.to raise_error(FioAPI::InvalidJsonResponse, 'Invalid JSON response')

      stub_bank(status: 200, body: '<response><result>', headers: { 'Content-Type' => 'text/xml' })
      expect { @list.from_last_fetch }.to raise_error(FioAPI::InvalidJsonResponse)

      stub_bank(status: 200, body: '{"accountStatement":"secret"}', headers: json)
      expect { @list.from_last_fetch }.to raise_error(FioAPI::InvalidJsonResponse, 'Invalid JSON response')
    end

    it 'should skip parts of a statement that have an unexpected shape' do
      body = '{"accountStatement":{"info":"x","transactionList":{"transaction":["x",{"column22":"x","column1":{"value":5}}]}}}'
      stub_bank(status: 200, body: body, headers: json)

      transactions = @list.from_last_fetch.transactions
      expect(transactions.map { |transaction| [transaction.transaction_id, transaction.amount] }).to eq [[nil, 5]]
    end

    it 'should not follow redirects' do
      stub_bank(status: 302, headers: { 'Location' => 'http://example.com/' })

      expect { @list.from_last_fetch }.to raise_error(FioAPI::ResponseError) { |error| expect(error.http_status).to eq 302 }
      expect(a_request(:get, 'http://example.com/')).not_to have_been_made
    end

    it 'should prefer its own token over the global one' do
      request = stub_bank(token: 'own', status: 200, body: empty_listing, headers: json)

      FioAPI::List.new(token: 'own').from_last_fetch
      expect(request).to have_been_requested
    end
  end

  describe 'request parameters' do
    let(:url) { %r{\Ahttps://fioapi\.fio\.cz/v1/rest/} }

    before { stub_request(:get, url).to_return(status: 200, body: '') }

    it 'should send times and date times as dates' do
      @list.by_date_range(Time.new(2026, 12, 1, 23, 30), DateTime.new(2026, 12, 2, 10))
      expect(a_request(:get, "https://fioapi.fio.cz/v1/rest/periods/#{FioAPI.token}/2026-12-01/2026-12-02/transactions.json")).to have_been_made
    end

    it 'should escape values, so that they can not change the path' do
      @list.set_last_fetch_id('1/../x?y#z')
      expect(a_request(:get, "https://fioapi.fio.cz/v1/rest/set-last-id/#{FioAPI.token}/1%2F..%2Fx%3Fy%23z/")).to have_been_made
    end

    it 'should not let an invalid URL quote the token' do
      allow(FioAPI::Request).to receive(:get).and_raise(URI::InvalidURIError, "bad URI: /last/#{FioAPI.token}/")

      expect { @list.from_last_fetch }.to raise_error(FioAPI::InvalidRequestError) do |error|
        expect(error.cause).to be_nil
        expect(error.full_message).not_to include FioAPI.token
      end
    end
  end

  it 'should raise an error when there is no token' do
    FioAPI.token = nil
    expect { @list.from_last_fetch }.to raise_error(FioAPI::MissingTokenError)
  end

  it 'should reject unknown options instead of using the global token' do
    expect { FioAPI::List.new(tokne: 'own') }.to raise_error(NoMethodError)
  end

  it 'should not fall back to the global token when its own one is empty' do
    expect { FioAPI::List.new(token: nil).from_last_fetch }.to raise_error(FioAPI::MissingTokenError)
  end
end
