import re

SECTION_KEYWORDS = {

    "summary": [
        "summary",
        "professional summary",
        "professional profile",
        "executive profile",
        "career overview",
        "professional background",
        "profiles"
    ],

    "skills": [
        "skills",
        "qualifications",
        "core strengths",
        "key skills",
        "language skills",
        "technical summary",
        "areas of expertise",
        "skills highlights",
        "skill highlights",
        "summary of skills",
        "skills and accomplishments"
    ],

    "experience": [
        "experience",
        "work experience",
        "professional experience",
        "relevant experience",
        "work history"
    ],

    "projects": [
        "projects",
        "personal projects",
        "key projects",
        "academic projects",
        "selected projects",
        "portfolio",
        "project experience"
    ],

    "education": [
        "education",
        "academic background",
        "educational background",
        "education and training"
    ],

    "certifications": [
        "certifications",
        "certifications and credentials"
    ],

    "accomplishments": [
        "accomplishments",
        "core accomplishments"
    ],

    "training": [
        "training"
    ],

    "affiliations": [
        "affiliations",
        "professional affiliations"
    ],

    "personal_information": [
        "personal information"
    ],

    "additional_information": [
        "additional information"
    ],

    "interests": [
        "interests"
    ]
}


def detect_sections(text):

    lines = text.split("\n")

    sections = {}

    current_section = "other"

    sections[current_section] = []

    for line in lines:

        clean_line = line.strip().lower()
        clean_line = clean_line.replace(":", "").replace("-", " ")

        found = False

        for section_name, keywords in SECTION_KEYWORDS.items():

            if clean_line in keywords:

                current_section = section_name

                if current_section not in sections:
                    sections[current_section] = []

                found = True

                break

        if not found:
            sections[current_section].append(line)

    return sections