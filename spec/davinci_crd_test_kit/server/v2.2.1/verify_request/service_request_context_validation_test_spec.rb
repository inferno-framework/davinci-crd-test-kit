require_relative(
  '../../../../../lib/davinci_crd_test_kit/server/v2.2.1/verify_request/service_request_context_validation_test'
)

RSpec.describe DaVinciCRDTestKit::V221::ServiceRequestContextValidationTest do
  let(:suite_id) { 'crd_server_v221' }
  let(:runnable) { described_class }
  let(:order_select_context) do
    json = File.read(File.join(
                       __dir__, '..', '..', '..', '..', '..',
                       'execution_scripts', 'prefetch',
                       'order-select-request_complete-prefetch.json'
                     ))
    JSON.parse(json)['context']
  end

  before do
    allow_any_instance_of(described_class).to receive(:inferno_base_url).and_return('http://example.com/inferno')
    allow_any_instance_of(described_class).to receive(:resource_is_valid?).and_return(true)
  end

  it 'accepts CommunicationRequest resources in order-select contexts' do
    result = run(runnable, { contexts: [order_select_context].to_json, invoked_hook: 'order-select' })

    expect(result.result).to eq('pass'), result.result_message
  end

  it 'accepts CommunicationRequest resources in order-sign contexts' do
    order_sign_context = order_select_context.except('selections')
    result = run(runnable, { contexts: [order_sign_context].to_json, invoked_hook: 'order-sign' })

    expect(result.result).to eq('pass'), result.result_message
  end
end
