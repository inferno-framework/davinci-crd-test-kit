require_relative 'attestation_instructions'

module DaVinciCRDTestKit
  module V221
    class MustSupportUseAttestationTest < Inferno::Test
      include AttestationNotes

      id :crd_v221_must_support_use_attestation
      ATTESTATION_TITLE = 'CRD client uses received must support data'.freeze
      title ATTESTATION_TITLE
      description %(
        During this test, the tester will confirm that the CRD client uses the mustSupport data it receives.
        To see the specifics of the attested requirements, click the "View Specification Requirements" link for this
        test.
      )
      flag_as_attestation
      verifies_requirements 'hl7.fhir.us.davinci-crd_2.2.1@conf-6'
      input_instructions ATTESTATION_INPUT_INSTRUCTIONS

      input :must_support_use_attestation,
            title: ATTESTATION_TITLE,
            description: %(
              I attest that the CRD client uses the mustSupport data it receives.
            ),
            type: 'radio',
            default: 'false',
            options: {
              list_options: [
                { label: 'Yes', value: 'true' },
                { label: 'No', value: 'false' }
              ]
            }
      input :must_support_use_attestation_note,
            title: 'Notes, if applicable:',
            type: 'textarea',
            optional: true

      run do
        add_attestation_notes_message(must_support_use_attestation_note)

        assert must_support_use_attestation == 'true'
      end
    end
  end
end
