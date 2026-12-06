import re


def sanitize_text(text: str) -> str:
    """
    Remove identifying information before provider calls.
    """

    text = re.sub(
        r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b",
        "[EMAIL]",
        text,
    )

    text = re.sub(
        r"\b\d{3}[-.]?\d{3}[-.]?\d{4}\b",
        "[PHONE]",
        text,
    )

    text = re.sub(
        r"-?\d+\.\d+\s*,\s*-?\d+\.\d+",
        "[COORDINATES]",
        text,
    )

    text = re.sub(
        r"profile_id=\S+",
        "[PROFILE_ID]",
        text,
    )

    # TODO:
    # [PERSON]
    # [PROFILE_ID]
    # [ADDRESS]

    return text


def is_safe_for_provider(text: str) -> bool:
    """
    Determine whether sanitized text still contains
    meaningful information for AI processing.
    """

    stripped = re.sub(r"\[(?:PERSON|EMAIL|PHONE|PROFILE_ID|COORDINATES|ADDRESS)\]", "", text).strip()
    if not re.search(r"[^\W\d_]", stripped):
        return False

    if stripped in {
        "",
        "[PERSON]",
        "[EMAIL]",
        "[PHONE]",
        "[PROFILE_ID]",
        "[COORDINATES]",
    }:
        return False

    return True
