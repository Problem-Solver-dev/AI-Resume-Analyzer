import re

def extract_email(text):

    pattern = r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'

    match = re.search(pattern, text)

    if match:
        return match.group()

    return None

def extract_phone(text):

    pattern = r'(\+?\d[\d\s().-]{8,}\d)'

    match = re.search(pattern, text)

    if match:
        return match.group().strip()

    return None

def extract_linkedin(text):

    pattern = r'(linkedin\.com/in/[^\s]+)'

    match = re.search(pattern, text, re.IGNORECASE)

    if match:
        return match.group()

    return None

def extract_github(text):

    pattern = r'(github\.com/[^\s]+)'

    match = re.search(pattern, text, re.IGNORECASE)

    if match:
        return match.group()

    return None

def extract_name(text):

    lines = text.split("\n")

    for line in lines[:10]:

        line = line.strip()

        if len(line.split()) >= 2 and len(line.split()) <= 4:

            if not any(char.isdigit() for char in line):

                return line

    return None

def extract_entities(text):

    return {

        "name": extract_name(text),

        "email": extract_email(text),

        "phone": extract_phone(text),

        "linkedin": extract_linkedin(text),

        "github": extract_github(text)
    }