require_relative '../../../../../lib/davinci_crd_test_kit/client/v2.2.1/client_cross_hook_group'
require_relative '../../../../../lib/davinci_crd_test_kit/generator/must_support_test_generator'

RSpec.describe DaVinciCRDTestKit::V221::RequestMustSupportReferenceResolution, :request do
  let(:suite_id) { 'crd_client_v221' }
  let(:test_session) { repo_create(:test_session, test_suite_id: suite_id) }
  let(:receiving_result) { repo_create(:result, test_session_id: test_session.id) }
  let(:fhir_server) { 'https://example/r4' }
  let(:vision_prescription_test) do
    Class.new(described_class) do
      config(options: { ig_version: 'v2.2.1',
                        profiles: [{ resource_type: 'VisionPrescription', profile_keys: ['vision_prescription'] }] })
    end
  end

  let(:patient) { { resourceType: 'Patient', id: 'p1' } }
  let(:encounter) { { resourceType: 'Encounter', id: 'e1' } }
  let(:practitioner) { { resourceType: 'Practitioner', id: 'pr1' } }
  let(:practitioner_role) { { resourceType: 'PractitionerRole', id: 'role1' } }

  def vision_prescription(prescriber: 'Practitioner/pr1', **elements)
    { resourceType: 'VisionPrescription', id: SecureRandom.hex(4), patient: { reference: 'Patient/p1' },
      encounter: { reference: "#{fhir_server}/Encounter/e1" }, prescriber: { reference: prescriber } }
      .merge(elements)
  end

  # A hook request carrying the given draft orders and a patient prefetch, along with a successful
  # read of each of the given resources made while it was processed. An order or extra prefetched
  # resource given as a [fullUrl, resource] pair is placed in its Bundle under that fullUrl, any other
  # under its URL on the FHIR server when it has an id. External
  # reads map the URL each was read from to the resource returned.
  def create_hook_request(orders, read: [], failed_reads: [], external_reads: {}, prefetched: [])
    hook_instance = SecureRandom.uuid
    body = { hook: 'order-sign', hookInstance: hook_instance, fhirServer: fhir_server,
             context: { draftOrders: bundle_of(orders) },
             prefetch: { patient:, others: bundle_of(prefetched) } }
    hook_request = repo_create(:request, test_session_id: test_session.id, request_body: body.to_json,
                                         result: receiving_result, tags: [DaVinciCRDTestKit::CROSS_HOOK_ANALYSIS_TAG])
    fetch_tags = [DaVinciCRDTestKit::DATA_FETCH_TAG, DaVinciCRDTestKit::HOOK_DATA_FETCH_TAG,
                  DaVinciCRDTestKit::TagMethods.hook_instance_data_fetch_tag(hook_instance)]
    read.each { |resource| create_read(resource, 200, fetch_tags) }
    failed_reads.each { |resource| create_read(resource, 404, fetch_tags) }
    # Reads from other servers are made without the access token, so lack the data fetch tag.
    external_reads.each { |url, resource| create_read(resource, 200, fetch_tags - [DaVinciCRDTestKit::DATA_FETCH_TAG], url:) }
    hook_request
  end

  def bundle_of(resources)
    entries = resources.map do |one|
      if one.is_a?(Array)
        { fullUrl: one.first, resource: one.last }
      elsif one[:id].present?
        { fullUrl: "#{fhir_server}/#{one[:resourceType]}/#{one[:id]}", resource: one }
      else
        { resource: one }
      end
    end
    { resourceType: 'Bundle', type: 'collection', entry: entries }
  end

  def create_read(resource, status, tags, url: "#{fhir_server}/#{resource[:resourceType]}/#{resource[:id]}")
    repo_create(:request, test_session_id: test_session.id, verb: 'get', direction: 'outgoing', url:, status:,
                          response_body: resource.to_json, result: receiving_result, tags:)
  end

  # The result returned by `run` does not carry its requests, so they are read back from the database.
  def attached_request_ids(result)
    Inferno::Repositories::Results::Model.find(id: result.id).requests.map(&:id)
  end

  def attached_urls(result)
    Inferno::Repositories::Results::Model.find(id: result.id).requests.map(&:url)
  end

  def all_types_selected(inputs = {})
    generator = DaVinciCRDTestKit::Generator::MustSupportTestGenerator
    {
      order_types_supported: DaVinciCRDTestKit::ProfilesAndResourceTypes::ORDER_RESOURCE_TYPES.to_json,
      supporting_types_supported: generator::SUPPORTING_TYPE_OPTIONS.to_json
    }.merge(inputs)
  end

  def without_practitioner_role
    generator = DaVinciCRDTestKit::Generator::MustSupportTestGenerator
    all_types_selected(supporting_types_supported: (generator::SUPPORTING_TYPE_OPTIONS - ['PractitionerRole']).to_json)
  end

  before do
    allow_any_instance_of(vision_prescription_test).to receive(:resource_is_valid?).and_return(true)
  end

  it 'skips when no hook requests have been received' do
    result = run(vision_prescription_test, all_types_selected)

    expect(result.result).to eq('skip')
    expect(result.result_message).to include('No hook requests received')
  end

  it 'skips when no instances of an expected resource type were observed' do
    create_hook_request([])

    result = run(vision_prescription_test, all_types_selected)

    expect(result.result).to eq('skip')
    expect(result.result_message)
      .to include('The tester indicated the CRD client supports the `VisionPrescription` resource type')
  end

  it 'skips when no instances of a resource type every CRD client must support were observed' do
    create_hook_request([])
    coverage_test = Class.new(described_class) do
      config(options: { ig_version: 'v2.2.1', profiles: [{ resource_type: 'Coverage', profile_keys: ['coverage'] }] })
    end

    result = run(coverage_test, all_types_selected)

    expect(result.result).to eq('skip')
    expect(result.result_message).to include('CRD clients are required to support the `Coverage` resource type')
  end

  # The must support element test counts such an instance, so this test must not report the type as
  # unobserved, but with no identity to resolve its relative references against they cannot be checked.
  it 'skips when no instance could be identified and its references cannot be resolved' do
    create_hook_request([vision_prescription.except(:id)])

    result = run(vision_prescription_test, all_types_selected)

    expect(result.result).to eq('skip')
    expect(result.result_message).to_not include('no instances were observed')
    expect(result.result_message).to include('Relative references on some instances were not checked')
  end

  it 'checks the absolute references of instances when none could be identified' do
    create_hook_request([[nil, vision_prescription]], read: [encounter, practitioner])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('skip')
    expect(result.result_message).to include('`prescriber`')
    expect(result.result_message).to_not include('`encounter`')
    expect(result.result_message).to include('Relative references on some instances were not checked')
  end

  it 'does not resolve a relative reference held by an instance without an identity' do
    unidentified = vision_prescription(encounter: { reference: 'Encounter/e1' })
    create_hook_request([vision_prescription.except(:encounter), [nil, unidentified]], read: [practitioner, encounter])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('skip')
    expect(result.result_message).to include('`encounter`')
    expect(result.result_message).to include('Relative references on some instances were not checked')
  end

  it 'resolves an absolute reference held by an instance without an identity' do
    identified = vision_prescription(encounter: { reference: 'Encounter/e1' })
    unidentified = vision_prescription(encounter: { reference: "#{fhir_server}/Encounter/e2" })
    create_hook_request([identified, [nil, unidentified]],
                        read: [practitioner, encounter.merge(id: 'e2')], failed_reads: [encounter])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('pass')
  end

  it 'checks the references of identified instances when only some could be identified' do
    create_hook_request([vision_prescription.except(:id), vision_prescription,
                         vision_prescription(prescriber: 'PractitionerRole/role1')],
                        read: [encounter, practitioner, practitioner_role])

    result = run(vision_prescription_test, all_types_selected)

    expect(result.result).to eq('pass')
  end

  it 'passes when no instances were observed of a resource type the tester declared unsupported' do
    create_hook_request([])

    result = run(vision_prescription_test, all_types_selected(order_types_supported: ['ServiceRequest'].to_json))

    expect(result.result).to eq('pass')
    expect(result.result_message).to include('No instances of VisionPrescription observed, and none expected')
  end

  it 'passes when references resolve to resources in the request or read while processing it' do
    create_hook_request([vision_prescription, vision_prescription(prescriber: 'PractitionerRole/role1')],
                        read: [encounter, practitioner, practitioner_role])

    result = run(vision_prescription_test, all_types_selected)

    expect(result.result).to eq('pass')
  end

  it 'resolves references to reads recorded under an equivalent form of the url' do
    create_hook_request([vision_prescription(encounter: { reference: 'HTTPS://EXAMPLE:443/r4/Encounter/e1' }),
                         vision_prescription(prescriber: 'PractitionerRole/role1')],
                        read: [encounter, practitioner_role],
                        external_reads: { 'https://Example/r4/Practitioner/pr1' => practitioner })

    result = run(vision_prescription_test, all_types_selected)

    expect(result.result).to eq('pass')
  end

  it 'requires every must support target profile to be demonstrated' do
    create_hook_request([vision_prescription], read: [encounter, practitioner])

    result = run(vision_prescription_test, all_types_selected)

    expect(result.result).to eq('skip')
    expect(result.result_message).to include('`prescriber` using profile [HRex PractitionerRole Profile](')
    expect(result.result_message).to_not include('[CRD Practitioner](')
  end

  it 'does not require target profiles for resource types the tester declared unsupported' do
    create_hook_request([vision_prescription], read: [encounter, practitioner])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('pass')
  end

  it 'skips when a populated element never resolves' do
    create_hook_request([vision_prescription], read: [practitioner], failed_reads: [encounter])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('skip')
    expect(result.result_message).to include('`encounter`')
  end

  it 'does not resolve a reference using a read made for a different hook request' do
    create_hook_request([vision_prescription], read: [practitioner])
    create_hook_request([], read: [encounter])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('skip')
    expect(result.result_message).to include('`encounter`')
  end

  it 'resolves references to contained resources' do
    order = vision_prescription(encounter: { reference: '#enc' }, contained: [encounter.merge(id: 'enc')])
    create_hook_request([order], read: [practitioner])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('pass')
  end

  it 'does not count a resolved resource that does not conform to the target profile' do
    allow_any_instance_of(vision_prescription_test).to receive(:resource_is_valid?) do |_test, resource:, **|
      resource.resourceType != 'Practitioner'
    end
    create_hook_request([vision_prescription], read: [encounter, practitioner])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('skip')
    expect(result.result_message).to include('`prescriber` using profile [CRD Practitioner](')
  end

  it 'validates against the version of each target profile the metadata was generated from' do
    profile_urls = []
    allow_any_instance_of(vision_prescription_test).to receive(:resource_is_valid?) do |_test, profile_url:, **|
      profile_urls << profile_url
      true
    end
    create_hook_request([vision_prescription], read: [encounter, practitioner])

    run(vision_prescription_test, without_practitioner_role)

    expect(profile_urls).to include('http://hl7.org/fhir/us/davinci-crd/StructureDefinition/profile-practitioner|2.2.1')
    expect(profile_urls).to all(include('|'))
  end

  describe 'when resources are identified by fullUrl' do
    let(:elsewhere) { 'https://elsewhere.example/r4' }

    it 'resolves an absolute reference to a resource carried under that fullUrl' do
      order = vision_prescription(prescriber: "#{elsewhere}/Practitioner/pr1")
      create_hook_request([order], read: [encounter],
                                   prefetched: [["#{elsewhere}/Practitioner/pr1", practitioner]])

      result = run(vision_prescription_test, without_practitioner_role)

      expect(result.result).to eq('pass')
    end

    it 'resolves a relative reference against the server of the resource holding it' do
      order = vision_prescription(encounter: { reference: 'Encounter/e1' })
      create_hook_request([["#{elsewhere}/VisionPrescription/vp1", order]],
                          prefetched: [["#{elsewhere}/Patient/p1", patient], ["#{elsewhere}/Encounter/e1", encounter],
                                       ["#{elsewhere}/Practitioner/pr1", practitioner]])

      result = run(vision_prescription_test, without_practitioner_role)

      expect(result.result).to eq('pass')
    end

    it 'does not resolve a relative reference to a resource with the same type and id on the FHIR server' do
      order = vision_prescription(encounter: { reference: 'Encounter/e1' })
      create_hook_request([["#{elsewhere}/VisionPrescription/vp1", order]], read: [encounter, practitioner])

      result = run(vision_prescription_test, without_practitioner_role)

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('`encounter`')
    end
  end

  it 'explains that relative references held by resources with a urn fullUrl cannot be resolved' do
    create_hook_request([['urn:uuid:5b0e7a1c-3f2d-4e8b-9c6a-1d4f7e2b8a90', vision_prescription]],
                        read: [encounter, practitioner])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('skip')
    expect(result.result_message).to include('Relative references on some instances were not checked because no ' \
                                             'base FHIR server could be identified.')
  end

  it 'does not explain urn fullUrls when no resource under test has one' do
    create_hook_request([vision_prescription], read: [practitioner], failed_reads: [encounter])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('skip')
    expect(result.result_message).to_not include('Relative references on some instances were not checked')
  end

  it 'does not explain urn fullUrls held only by resources of other types' do
    create_hook_request([vision_prescription], read: [practitioner], failed_reads: [encounter],
                                               prefetched: [['urn:uuid:9e3c2b7d-1a4f-4c6e-8b5d-2f7a9c1e4b60', patient]])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('skip')
    expect(result.result_message).to_not include('Relative references on some instances were not checked')
  end

  # A search made while processing the hook request, such as for the Coverage when none was
  # prefetched, returns a Bundle whose entries are identified only by their fullUrls.
  describe 'with resources read through a search' do
    let(:search_url) { "#{fhir_server}/Practitioner?_id=pr1" }

    def searchset(entry)
      { resourceType: 'Bundle', type: 'searchset', entry: [entry] }
    end

    it 'resolves a reference to a search result identified by its fullUrl' do
      search_result = searchset({ fullUrl: "#{fhir_server}/Practitioner/pr1", resource: practitioner })
      create_hook_request([vision_prescription], read: [encounter], external_reads: { search_url => search_result })

      result = run(vision_prescription_test, without_practitioner_role)

      expect(result.result).to eq('pass')
    end

    it 'does not resolve a reference to a search result without a fullUrl' do
      search_result = searchset({ resource: practitioner })
      create_hook_request([vision_prescription], read: [encounter], external_reads: { search_url => search_result })

      result = run(vision_prescription_test, without_practitioner_role)

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('`prescriber`')
    end
  end

  describe 'with a reference to a resource on another server' do
    let(:external_url) { 'https://elsewhere.example/r4/Practitioner/pr1' }
    let(:order) { vision_prescription(prescriber: external_url) }

    it 'resolves it to the resource read from that server' do
      create_hook_request([order], read: [encounter], external_reads: { external_url => practitioner })

      result = run(vision_prescription_test, without_practitioner_role)

      expect(result.result).to eq('pass')
    end

    it 'does not resolve it when the read from that server did not succeed' do
      create_hook_request([order], read: [encounter])

      result = run(vision_prescription_test, without_practitioner_role)

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('`prescriber`')
    end

    it 'does not resolve it to a resource with the same type and id from the FHIR server' do
      create_hook_request([order], read: [encounter, practitioner])

      result = run(vision_prescription_test, without_practitioner_role)

      expect(result.result).to eq('skip')
    end

    it 'does not resolve it to a resource the read returned under a different id' do
      create_hook_request([order], read: [encounter], external_reads: { external_url => practitioner.merge(id: 'x') })

      result = run(vision_prescription_test, without_practitioner_role)

      expect(result.result).to eq('skip')
    end
  end

  it 'does not count a resolved resource of a type the target profile does not constrain' do
    create_hook_request([vision_prescription(prescriber: 'Patient/p1')], read: [encounter])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('skip')
    expect(result.result_message).to include('`prescriber` using profile [CRD Practitioner](')
  end

  it 'does not count a must support element populated only with logical references' do
    order = vision_prescription(prescriber: nil).merge(prescriber: { display: 'Dr. Smith' })
    create_hook_request([order], read: [encounter])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('skip')
    expect(result.result_message).to include('`prescriber` using profile [CRD Practitioner](')
  end

  # A reference that is not a string is malformed, so it is counted as populated but cannot resolve,
  # the same as a logical reference.
  it 'counts a must support element whose reference is not a string as populated but unresolved' do
    order = vision_prescription(prescriber: nil).merge(prescriber: { reference: { reference: 'Practitioner/pr1' } })
    create_hook_request([order], read: [encounter, practitioner])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('skip')
    expect(result.result_message).to include('`prescriber` using profile [CRD Practitioner](')
  end

  it 'passes when a reference that is not a string sits alongside a literal one that resolves' do
    malformed = vision_prescription(prescriber: nil).merge(prescriber: { reference: 42 })
    create_hook_request([malformed, vision_prescription], read: [encounter, practitioner])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('pass')
  end

  it 'passes when a logical reference sits alongside a literal one that resolves' do
    logical = vision_prescription(prescriber: nil).merge(prescriber: { display: 'Dr. Smith' })
    create_hook_request([logical, vision_prescription], read: [encounter, practitioner])

    result = run(vision_prescription_test, without_practitioner_role)

    expect(result.result).to eq('pass')
  end

  describe 'an element none of whose several target profiles must each be demonstrated' do
    let(:encounter_test) do
      Class.new(described_class) do
        config(options: { ig_version: 'v2.2.1',
                          profiles: [{ resource_type: 'Encounter', profile_keys: ['encounter'] }] })
      end
    end
    let(:appointment) { { resourceType: 'Appointment', id: 'a1' } }

    def encounter_with_appointment(reference)
      { resourceType: 'Encounter', id: 'e1', appointment: [{ reference: }] }
    end

    before do
      allow_any_instance_of(encounter_test).to receive(:resource_is_valid?).and_return(true)
    end

    it 'passes when a reference resolves to a resource conforming to any one of them' do
      create_hook_request([encounter_with_appointment('Appointment/a1')], read: [appointment])

      expect(run(encounter_test, all_types_selected).result).to eq('pass')
    end

    it 'skips when the only resolved resource is of a type none of them constrain' do
      create_hook_request([encounter_with_appointment('Patient/p1')])

      result = run(encounter_test, all_types_selected)

      expect(result.result).to eq('skip')
      expect(result.result_message)
        .to include('`appointment` using any of profiles [CRD Appointment with Order](')
    end

    it 'skips when the resolved resource conforms to none of them' do
      allow_any_instance_of(encounter_test).to receive(:resource_is_valid?).and_return(false)
      create_hook_request([encounter_with_appointment('Appointment/a1')], read: [appointment])

      expect(run(encounter_test, all_types_selected).result).to eq('skip')
    end

    it 'does not check the element when the tester declared every target type unsupported' do
      create_hook_request([encounter_with_appointment('Patient/p1')])

      supporting_types = (DaVinciCRDTestKit::Generator::MustSupportTestGenerator::SUPPORTING_TYPE_OPTIONS -
                          ['Appointment']).to_json
      result = run(encounter_test, all_types_selected(supporting_types_supported: supporting_types))

      expect(result.result).to eq('pass')
    end
  end

  describe 'a target that is a base FHIR resource definition' do
    let(:practitioner_role_test) do
      Class.new(described_class) do
        config(options: { ig_version: 'v2.2.1',
                          profiles: [{ resource_type: 'PractitionerRole', profile_keys: ['practitioner_role'] }] })
      end
    end
    let(:endpoint) { { resourceType: 'Endpoint', id: 'ep1' } }

    def role_with_endpoint(reference)
      { resourceType: 'PractitionerRole', id: 'role1', endpoint: [{ reference: }] }
    end

    it 'validates a resource of that type against the base definition' do
      profile_urls = []
      allow_any_instance_of(practitioner_role_test).to receive(:resource_is_valid?) do |_test, profile_url:, **|
        profile_urls << profile_url
        true
      end
      create_hook_request([role_with_endpoint('Endpoint/ep1')], read: [endpoint])

      expect(run(practitioner_role_test, all_types_selected).result).to eq('pass')
      expect(profile_urls).to eq(['http://hl7.org/fhir/StructureDefinition/Endpoint|4.0.1'])
    end

    it 'skips when the resource of that type does not conform to the base definition' do
      allow_any_instance_of(practitioner_role_test).to receive(:resource_is_valid?).and_return(false)
      create_hook_request([role_with_endpoint('Endpoint/ep1')], read: [endpoint])

      expect(run(practitioner_role_test, all_types_selected).result).to eq('skip')
    end

    it 'skips when the reference resolves to a resource of another type' do
      create_hook_request([role_with_endpoint('Patient/p1')])

      result = run(practitioner_role_test, all_types_selected)

      expect(result.result).to eq('skip')
      expect(result.result_message).to include('`endpoint` using profile [Endpoint](https://hl7.org/fhir/R4/endpoint.html)')
    end
  end

  describe 'request association' do
    it 'attaches only the hook requests carrying the resource type under test' do
      with_order = create_hook_request([vision_prescription], read: [encounter, practitioner, practitioner_role])
      without_order = create_hook_request([])

      vision_prescription_result = run(vision_prescription_test, all_types_selected)

      expect(attached_request_ids(vision_prescription_result)).to include(with_order.id)
      expect(attached_request_ids(vision_prescription_result)).to_not include(without_order.id)
    end

    it 'attaches every considered hook request when none carried the resource type' do
      requests = [create_hook_request([]), create_hook_request([])]

      vision_prescription_result = run(vision_prescription_test, all_types_selected)

      expect(attached_request_ids(vision_prescription_result)).to match_array(requests.map(&:id))
    end

    it 'attaches the reads that references from the resource type resolved to' do
      hook_request = create_hook_request([vision_prescription], read: [encounter, practitioner])

      result = run(vision_prescription_test, without_practitioner_role)

      expect(attached_urls(result)).to contain_exactly(
        hook_request.url, "#{fhir_server}/Encounter/e1", "#{fhir_server}/Practitioner/pr1"
      )
    end

    it 'attaches the failed read of a reference that did not resolve' do
      hook_request = create_hook_request([vision_prescription], read: [encounter], failed_reads: [practitioner])

      result = run(vision_prescription_test, without_practitioner_role)

      expect(result.result).to eq('skip')
      expect(attached_urls(result)).to contain_exactly(
        hook_request.url, "#{fhir_server}/Encounter/e1", "#{fhir_server}/Practitioner/pr1"
      )
    end

    it 'does not attach reads no reference from the resource type pointed to' do
      unrelated = { resourceType: 'Organization', id: 'o1' }
      hook_request = create_hook_request([vision_prescription], read: [encounter, practitioner, unrelated])

      result = run(vision_prescription_test, without_practitioner_role)

      expect(attached_urls(result)).to_not include("#{fhir_server}/Organization/o1")
      expect(attached_urls(result)).to include(hook_request.url)
    end
  end
end
