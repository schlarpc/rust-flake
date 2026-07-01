import json
import re
import sys

REGEX_CHECKS = {
    "project_name": {
        "value": r""" {{ cookiecutter.project_name | jsonify }} """,
        "pattern": r"^[A-Za-z0-9-]+$",
    },
}


def main():
    for check_name, check in REGEX_CHECKS.items():
        value = json.loads(check["value"])
        if not re.match(check["pattern"], value):
            print(
                f"ERROR: {value!r} is not a valid {check_name}, must match {check['pattern']!r}",
                file=sys.stderr,
            )
            sys.exit(1)


if __name__ == "__main__":
    main()
