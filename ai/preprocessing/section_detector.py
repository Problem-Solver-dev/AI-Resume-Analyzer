import re

SECTION_KEYWORDS = {
    "skills": [
        "skills",
        "technical skills",
        "core competencies",
        "technologies"
    ],

    "education": [
        "education",
        "academic background",
        "qualifications"
    ],

    "experience": [
        "experience",
        "work experience",
        "professional experience",
        "employment history"
    ],

    "projects": [
        "projects",
        "academic projects",
        "personal projects"
    ],

    "certifications": [
        "certifications",
        "certificates",
        "licenses"
    ]
}


def detect_sections(text):

    lines = text.split("\n")

    sections = {}

    current_section = "other"

    sections[current_section] = []

    for line in lines:

        clean_line = line.strip().lower()

        found = False

        for section_name, keywords in SECTION_KEYWORDS.items():

            if clean_line in keywords:

                current_section = section_name

                sections[current_section] = []

                found = True

                break

        if not found:
            sections[current_section].append(line)

    return sections