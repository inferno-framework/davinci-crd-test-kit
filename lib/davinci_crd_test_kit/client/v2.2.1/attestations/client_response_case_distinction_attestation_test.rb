require_relative 'attestation_instructions'

module DaVinciCRDTestKit
  module V221
    class ResponseCaseDistinctionAttestationTest < Inferno::Test
      id :crd_v221_response_case_distinction_attestation
      ATTESTATION_TITLE = 'CRD client distinguishes different response cases to users'.freeze
      title ATTESTATION_TITLE
      description %(
        During this test, the tester will confirm that the CRD client distinguishes the different CRD
        response cases when presenting results to users.
        To see the specifics of the attested requirements, click the "View Specification Requirements" link for this
        test.
      )
      flag_as_attestation
      verifies_requirements 'hl7.fhir.us.davinci-crd_2.2.1@impl-1'
      input_instructions ATTESTATION_INPUT_INSTRUCTIONS

      input :response_case_distinction_attestation,
            title: ATTESTATION_TITLE,
            description: %(
              I attest that the CRD client distinguishes the different CRD response cases when presenting
              results to users.
            ),
            type: 'radio',
            default: 'false',
            options: {
              list_options: [
                { label: 'Yes', value: 'true' },
                { label: 'No', value: 'false' }
              ]
            }
      input :response_case_distinction_attestation_note,
            title: 'Notes, if applicable:',
            type: 'textarea',
            optional: true

      run do
        if response_case_distinction_attestation_note.present?
          add_message(:info,
                      "Attestation notes: #{response_case_distinction_attestation_note}")
        end

        assert response_case_distinction_attestation == 'true'
      end
    end
  end
end
