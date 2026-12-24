# Testing a Payer’s CRD Service for the (g)(31) Order-Sign Workflow

[(g)(31)](https://healthit.gov/test-method/provider-prior-authorization-api-coverage-requirements-discovery/)
is the ONC certification criterion for coverage requirements discovery in provider health IT.
The [ONC Certification (g)(31) Test Kit](https://github.com/onc-healthit/onc-certification-g31-test-kit/blob/v1.0.0/docs/Walkthrough.md#step-3-order-sign-hook-invocation)
simulates a payer and checks whether a provider system can request and process coverage requirements
when signing an order. Payers can use this voluntary procedure to check that their CRD service can
support that workflow before connecting to a provider system.

A **Pass**, as defined by the [Passing checklist](#passing-checklist) below, means that, for the
orders tested, your endpoint completed those exchanges with Inferno acting as the provider
and met the [CRD v2.2.1](https://hl7.org/fhir/us/davinci-crd/2.2.1/en/index.html)
checks in this guide. This guide does not test server conformance to the full CRD implementation guide.

## Discover the service

Follow the [v2.2.1 server setup instructions](Server-Instructions-v2.2.1#pre-execution-setup-and-required-information)
and [Quick Start](Server-Instructions-v2.2.1#quick-start) through **1 Discovery**.
Identify the `order-sign` service ID that advertises CRD version `2.2`. Use that service and the
same Inferno session for the steps below.

## Prepare the requests

The [CRD order-sign specification](https://hl7.org/fhir/us/davinci-crd/2.2.1/en/hooks.html#order-sign)
covers `CommunicationRequest`, `DeviceRequest`, `MedicationRequest`,
`NutritionOrder`, `ServiceRequest`, and `VisionPrescription`. Test each type applicable to the
plan’s coverage or documentation requirements.

- For each applicable type, choose a draft order that will elicit a new Coverage Information
  system action. Use an order without an existing `coverage-information` extension and populate
  `prefetch` according to the selected service’s discovery entry.
- Choose cases whose responses together demonstrate the Coverage Information Must Support elements
  checked by **3.7.02**.
- Include one case where the payer needs to retrieve additional data during the hook call.
  Supply the needed resource in **Mock EHR Data** so you can verify a successful retrieval.

## Run the hook tests

1. Run **3.4 order-sign** with the selected service ID, your prepared requests, and **Mock EHR Data**.
   If you have multiple requests, submit them as one JSON array. Inferno also repeats a request
   with `coverage-info=false`, as a provider may do when contacting a secondary payer.
2. When 3.4 finishes, run **3.7 Cross-Invocation Response Validation**.
3. If you correct an input or add a case, rerun 3.4 with the full set of requests, then rerun 3.7.
   Inferno uses the requests from the latest 3.4 run.

## Passing checklist

Use the individual test results on the **Report** page. The overall suite result includes optional
groups and can be green even when an `order-sign` test fails. Record a **Pass** for this procedure
when every box is checked.

- [ ] **Discovery.** Tests **1.01–1.04** pass and the discovery response lists the selected
  `order-sign` service with version `2.2`. If discovery advertises prefetch for a CRD service,
  **1.05–1.06** also pass. Resolve any **1.06** warning for a query intended to request standard prefetch data.
- [ ] **Invocation and request data.** **3.4.1.01** and **3.4.2.01–3.4.2.03** pass. A failure
  under **3.4.2 Requests** identifies a problem with the supplied test data. Correct it and rerun.
- [ ] **Coverage Information.** **3.4.3.01** and **3.4.3.05–3.4.3.07** pass. Check each request
  you supplied for HTTP 200 and an `update` system action that adds the expected coverage
  information and preserves the rest of the order.
- [ ] **Suppression.** **3.4.3.12** passes for Inferno’s `coverage-info=false` follow-up.
- [ ] **Must Support.** **3.7.02** passes across the submitted orders.
- [ ] **FHIR retrieval (manual).** In the test session’s left navigation, select **3.4 order-sign**.
  Expand **3.4.1.01 Inferno invokes the selected hook** and open **Requests**. Click **Details**
  for the outgoing hook POST to find `fhirServer` and `fhirAuthorization.access_token` in its
  **Request Body**. Open **Details** for the payer’s incoming FHIR read or search. Confirm the URL
  uses that FHIR server, the `Authorization` header uses that bearer token, and the **Response Body**
  contains the expected resource (a matching entry for a search). You can also verify the same
  exchange in the payer’s HTTP logs.

If a required check fails, correct the issue and rerun the affected tests. A skipped required
check or an unverified FHIR retrieval leaves the demonstration incomplete.
