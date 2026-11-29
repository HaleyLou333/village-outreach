from app.services.ai_privacy import (
    sanitize_text,
    is_safe_for_provider,
)


def test_email_redaction():
    result = sanitize_text(
        "Contact me at john@example.com"
    )

    assert result == "Contact me at [EMAIL]"


def test_phone_redaction():
    result = sanitize_text(
        "Call me at 555-123-4567"
    )

    assert result == "Call me at [PHONE]"


def test_multiple_redactions():
    result = sanitize_text(
        "Email john@example.com or call 555-123-4567"
    )

    assert result == "Email [EMAIL] or call [PHONE]"


def test_provider_safety_blocks_empty_text():
    assert is_safe_for_provider("") is False


def test_provider_safety_blocks_email_only():
    assert is_safe_for_provider("[EMAIL]") is False


def test_provider_safety_blocks_phone_only():
    assert is_safe_for_provider("[PHONE]") is False


def test_provider_safety_blocks_person_only():
    assert is_safe_for_provider("[PERSON]") is False


def test_provider_safety_allows_meaningful_text():
    assert (
            is_safe_for_provider(
                "[EMAIL] needs help paying rent"
            )
            is True
    )


def test_provider_safety_allows_time_sensitive_request():
    assert (
            is_safe_for_provider(
                "[PHONE] received an eviction notice"
            )
            is True
    )

def test_coordinate_redaction():
    result = sanitize_text(
        "Need help near 35.6528, -97.4781"
    )

    assert result == "Need help near [COORDINATES]"


def test_provider_safety_blocks_coordinates_only():
    assert is_safe_for_provider("[COORDINATES]") is False


def test_profile_id_redaction():
    result = sanitize_text(
        "profile_id=12345 needs food assistance"
    )

    assert result == "[PROFILE_ID] needs food assistance"


def test_provider_safety_blocks_profile_id_only():
    assert is_safe_for_provider("[PROFILE_ID]") is False