require_relative '../cross_suite/cards_identification'
require_relative '../cross_suite/profiles_and_resource_types'

module DaVinciCRDTestKit
  module CRDClientOptions
    SMART_1 = 'smart_app_launch_1'.freeze
    SMART_2 = 'smart_app_launch_2'.freeze

    SMART_1_REQUIREMENT = { smart_app_launch_version: SMART_1 }.freeze
    SMART_2_REQUIREMENT = { smart_app_launch_version: SMART_2 }.freeze

    US_CORE_3 = 'us_core_3'.freeze
    US_CORE_6 = 'us_core_6'.freeze
    US_CORE_7 = 'us_core_7'.freeze

    US_CORE_3_REQUIREMENT = { us_core_version: US_CORE_3 }.freeze
    US_CORE_6_REQUIREMENT = { us_core_version: US_CORE_6 }.freeze
    US_CORE_7_REQUIREMENT = { us_core_version: US_CORE_7 }.freeze

    US_CORE_3_RESOURCE_TYPES = %w[
      AllergyIntolerance CarePlan CareTeam Condition Device DiagnosticReport DocumentReference Encounter Goal
      Immunization Location Medication MedicationRequest Observation Organization Patient Practitioner
      PractitionerRole Procedure Provenance
    ].freeze

    US_CORE_6_7_RESOURCE_TYPES = %w[
      AllergyIntolerance CarePlan CareTeam Condition Coverage Device DiagnosticReport DocumentReference Encounter
      Goal Immunization Location Medication MedicationDispense MedicationRequest Observation Organization Patient
      Practitioner PractitionerRole Procedure Provenance QuestionnaireResponse RelatedPerson ServiceRequest
      Specimen
    ].freeze

    ACCESS_TOKEN_SCOPES_WIKI_URL =
      'https://github.com/inferno-framework/davinci-crd-test-kit/wiki/Client-Details#access-token-scopes'.freeze

    def self.us_core_resource_types(us_core_version)
      case us_core_version
      when US_CORE_3
        US_CORE_3_RESOURCE_TYPES
      when US_CORE_6, US_CORE_7
        US_CORE_6_7_RESOURCE_TYPES
      else
        []
      end
    end

    # Resource types that a must support Reference element of a CRD profile can point to and that are
    # neither US Core 6.1.0/7.0.0 types nor request types. Inferno reads the references it finds in
    # hook requests with the hook request access token. Elements that can reference any resource type
    # (`DeviceRequest.basedOn`, `CommunicationRequest.basedOn`) are not covered.
    MUST_SUPPORT_REFERENCE_RESOURCE_TYPES = %w[
      Endpoint HealthcareService ImmunizationRecommendation RelatedPerson
    ].freeze

    # Order types the CRD client must grant at least read access to in the hook request access token:
    # those the tester declared support for, which Inferno reads when they are the target of a Coverage
    # Information response. Order types that are US Core types are left out, since read and search
    # access to them is already required.
    def self.required_order_scope_resource_types(order_types_supported, us_core_version)
      (ProfilesAndResourceTypes::ORDER_RESOURCE_TYPES & Array(order_types_supported)) -
        us_core_resource_types(us_core_version)
    end

    # Resource types that the CRD client may grant access to in the hook request access token beyond
    # the US Core types it must grant:
    # - the types that Coverage Information responses can target (the order types, Appointment and
    #   Encounter), which Inferno reads with that token to check that the coverage-information
    #   extension was stored.
    # - the types referenced from must support elements, which Inferno reads during a hook invocation.
    # - with US Core 3.1.1, Coverage: it is not a US Core 3.1.1 type, but Inferno searches for the
    #   patient's active Coverage with that token during a hook invocation when none is prefetched.
    def self.optional_scope_resource_types(us_core_version)
      optional_types = CardsIdentification::COVERAGE_INFO_EXPECTED_RESOURCE_TYPES +
                       MUST_SUPPORT_REFERENCE_RESOURCE_TYPES
      optional_types += ['Coverage'] if us_core_version == US_CORE_3
      optional_types - us_core_resource_types(us_core_version)
    end
  end
end
