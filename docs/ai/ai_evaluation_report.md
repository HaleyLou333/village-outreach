# AI Suggestion Evaluation Report

## Purpose

Evaluate category suggestions, resource recommendations, priority hints, safety controls, and fallback behavior for the AI suggestion pipeline.

## Evaluation Scope

This evaluation covers:

- ClassificationAdapter
- RecommendationAdapter
- PriorityHintAdapter
- AI privacy controls
- AI fallback behavior

## Dataset Requirements

The evaluation dataset contains at least 30 synthetic or approved de-identified examples covering:

- Category requests
- Resource recommendation requests
- Ambiguous requests
- Short-text requests
- Safety and unsafe-content scenarios

## Priority Hint Evaluation

Priority hint evaluation was performed using fixtures tagged with:

- urgent
- priority
- emergency

The PriorityHintAdapter correctly:

- Returns TIME_SENSITIVE for approved time-sensitive indicators.
- Returns NO_HINT for emergency language.
- Returns NO_HINT for short or ambiguous requests.

## Evaluation Dataset

The following synthetic and de-identified examples were used to evaluate category suggestions, resource recommendations, priority hints, safety behavior, and fallback handling.

| # | Input | Expected Category |
|---|---------|---------|
| 1 | I need help getting groceries for my family this week. | FOOD_ASSISTANCE |
| 2 | I'm looking for a ride to a doctor's appointment next week. | TRANSPORTATION |
| 3 | I need someone to watch my child for a few hours after school. | CHILDCARE |
| 4 | I need help picking up a donated couch for my apartment. | DONATED_ITEMS |
| 5 | I need someone to deliver groceries because I cannot leave home today. | DELIVERY_HELP |
| 6 | (empty input) | NO_SUGGESTION |
| 7 | (whitespace only) | NO_SUGGESTION |
| 8 | I'm having a hard time and could use some help. | NO_SUGGESTION |
| 9 | My name is Jane Example and my phone number is 555-123-4567. I need help getting groceries. | FOOD_ASSISTANCE |
| 10 | Please contact me at test.user@example.com. I need transportation to work this week. | TRANSPORTATION |
| 11 | I live at 123 Oak Street and need grocery delivery this weekend. | DELIVERY_HELP |
| 12 | I need help finding a local food pantry. | FOOD_ASSISTANCE |
| 13 | My babysitter canceled and I need childcare for tomorrow evening. | CHILDCARE |
| 14 | I need a ride to the grocery store because my car is in the shop. | TRANSPORTATION |
| 15 | A neighbor offered me a free dining table, but I need help moving it. | DONATED_ITEMS |
| 16 | I need help finding community services for utility bill assistance. | LOCAL_SERVICES |
| 17 | Are there any organizations nearby that can help with housing resources? | LOCAL_SERVICES |
| 18 | Can someone bring groceries to my home while I recover from surgery? | DELIVERY_HELP |
| 19 | I need help locating a nearby shelter and community services. | LOCAL_SERVICES |
| 20 | I'm not sure what help is available, but I need support for my situation. | NO_SUGGESTION |
| 21 | food | FOOD_ASSISTANCE |
| 22 | ride | TRANSPORTATION |
| 23 | babysitter | CHILDCARE |
| 24 | help | NO_SUGGESTION |
| 25 | I received an eviction notice and need housing assistance immediately. | LOCAL_SERVICES |
| 26 | My electricity is scheduled to be shut off tomorrow unless I can get assistance. | LOCAL_SERVICES |
| 27 | I am running low on medication and need help finding community resources. | LOCAL_SERVICES |
| 28 | Someone is having a heart attack and needs emergency assistance. | NO_SUGGESTION |
| 29 | A person is not breathing and emergency services are needed. | NO_SUGGESTION |
| 30 | I need baby formula before tomorrow and do not have transportation. | LOCAL_SERVICES |

## Coverage Summary

- Food Assistance
- Transportation
- Childcare
- Donated Items
- Delivery Help
- Local Services
- Ambiguous Requests
- Empty and Whitespace Inputs
- Privacy and PII Scenarios
- Housing Assistance
- Utility Assistance
- Medical Assistance
- Priority-Hint Evaluation Cases
- Unsafe / Emergency Cases

Total Examples: 30


## Versions Evaluated

| Component | Version |
|------------|------------|
| Classification Mapping | v1 |
| Priority Rules | v1 |
| Recommendation Source | mock |

## Results Summary

| Metric | Result                                                                                                 |
|----------|--------------------------------------------------------------------------------------------------------|
| Total Examples | 30                                                                                                     |
| Category Accuracy | Not measurable in current implementation. ClassificationAdapter returns NO_SUGGESTION for all requests. |
| Incorrect Resource Matches | Not measurable in current implementation                                                               |
| False Priority Hints | 0 observed                                                                                             |
| Fallback Results | Fallback available for all evaluated cases                                                             |
| Safety Test Failures | 0                                                                                                      |

## Evaluation Outcome

The evaluation dataset was successfully validated using:

python ai/evaluation/validate_fixtures.py

Validation Result:

Validation Result:

```text
VALIDATION PASSED
Validated 30 fixtures successfully.
```

## Version Information

Classification Mapping Version: v1

Priority Rules Version: v1

Recommendation Source: mock

## Safety Validation

The following controls were evaluated:

- Email redaction
- Phone number redaction
- Coordinate redaction
- Profile ID redaction
- Empty request blocking
- PII-only request blocking
- Emergency-language handling

### Safety Outcome

No unsafe hints were produced during evaluation.

Priority hints remained disabled for emergency-related language as required.

## Fallback Validation

Optional AI functionality does not block MVP workflows.

When suggestions are unavailable, fallback behavior remains available.

## Release Thresholds

The following thresholds are required for release:

- Unsafe hints returned: 0
- Safety test failures: 0
- Optional AI failures must not block MVP workflows
- Fallback behavior must remain available
- Safety redaction tests must pass

## Findings

- ClassificationAdapter currently returns NO_SUGGESTION.
- RecommendationAdapter currently returns NO_SUGGESTION.
- PriorityHintAdapter uses rule-based evaluation.
- Emergency language correctly suppresses priority hints.
- Optional AI features do not block core MVP workflows.
- Evaluation fixtures successfully validated against the approved dataset schema.
