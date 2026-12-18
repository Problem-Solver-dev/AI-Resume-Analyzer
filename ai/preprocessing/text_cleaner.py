import re


def clean_text(text: str) -> str:
    """Clean extracted resume text by removing artifacts and normalizing whitespace."""
    if not text:
        return ""

    # Remove zero-width / BOM chars and known PDF mojibake artifacts
    text = text.replace("\u200b", "").replace("\ufeff", "").replace("\xa0", " ")
    text = (
        text.replace("ï¼", " ")
        .replace("â€¢", "•")
        .replace("â€“", "-")
        .replace("â€”", "-")
        .replace("\u00c2", " ")
        .replace("Ã‚", " ")
    )

    # Normalize smart quotes and dashes
    replacements = {
        "\u2018": "'",
        "\u2019": "'",
        "\u201c": '"',
        "\u201d": '"',
        "\u2013": "-",
        "\u2014": "-",
        "\r\n": "\n",
        "\r": "\n",
    }
    for src, dst in replacements.items():
        text = text.replace(src, dst)

    # Collapse repeated spaces/tabs and excess blank lines
    text = re.sub(r"[ \t]+", " ", text)
    text = re.sub(r"\n[ \t]+", "\n", text)
    text = re.sub(r"\n{2,}", "\n", text)

    return text.strip()
