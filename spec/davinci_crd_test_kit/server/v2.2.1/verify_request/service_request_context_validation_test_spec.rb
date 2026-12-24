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
    context = communication_request_only_context

    result = run(runnable, { contexts: [context].to_json, invoked_hook: 'order-select' })

    expect(result.result).to eq('pass'), result.result_message
  end

  it 'accepts CommunicationRequest resources in order-sign contexts' do
    order_sign_context = communication_request_only_context.except('selections')

    result = run(runnable, { contexts: [order_sign_context].to_json, invoked_hook: 'order-sign' })

    expect(result.result).to eq('pass'), result.result_message
  end

  def communication_request_only_context
    context = order_select_context.deep_dup
    communication_request_entries = context
      .dig('draftOrders', 'entry')
      .select { |entry| entry.dig('resource', 'resourceType') == 'CommunicationRequest' }

    expect(communication_request_entries).to_not be_empty

    context['draftOrders']['entry'] = communication_request_entries
    context['selections'] = communication_request_entries.map do |entry|
      resource = entry['resource']
      "#{resource['resourceType']}/#{resource['id']}"
    end
    context
  end
end
