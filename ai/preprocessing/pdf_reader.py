import fitz


def extract_text(pdf_path):
    """Extract plain text from a PDF file path."""
    with fitz.open(pdf_path) as doc:
        return "".join(page.get_text() for page in doc)


def extract_text_from_bytes(pdf_bytes: bytes) -> str:
    """Extract plain text from raw PDF bytes."""
    with fitz.open(stream=pdf_bytes, filetype="pdf") as doc:
        return "".join(page.get_text() for page in doc)
