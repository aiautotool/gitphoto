"""Import public KCT Vault OAuth fields only."""
import pathlib
import plistlib
import re
import sys


def settings(data):
    client = data.get("CLIENT_ID", "")
    scheme = ".".join(reversed(client.split(".")))
    if (data.get("PROJECT_ID") != "lichamvn-4922d"
            or data.get("BUNDLE_ID") != "com.example.kctVault"
            or not re.fullmatch(r"435063156240-[a-z0-9]+\.apps\.googleusercontent\.com", client)
            or scheme != data.get("REVERSED_CLIENT_ID")):
        raise ValueError("Expected KCT Vault iOS client in lichamvn-4922d with matching URL scheme")
    return f"KCV_GOOGLE_CLIENT = {client}\nKCV_GOOGLE_SCHEME = {scheme}\n"


if __name__ == "__main__":
    with open(sys.argv[1], "rb") as source:
        config = settings(plistlib.load(source))
    target = pathlib.Path(__file__).resolve().parents[1] / "ios/Flutter/Google.local.xcconfig"
    target.write_text(config)
