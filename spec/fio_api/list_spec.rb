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

    it 'should prefer its own token over the global one' do
      request = stub_bank(token: 'own', status: 200, body: empty_listing, headers: json)

      FioAPI::List.new(token: 'own').from_last_fetch
      expect(request).to have_been_requested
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
