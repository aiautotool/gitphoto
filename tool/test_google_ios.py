import unittest
from google_ios import settings


class GoogleConfiguration(unittest.TestCase):
    def test_allowlist_and_binding(self):
        client = "435063156240-test.apps.googleusercontent.com"
        scheme = ".".join(reversed(client.split(".")))
        data = dict(PROJECT_ID="lichamvn-4922d", BUNDLE_ID="com.example.kctVault",
                    CLIENT_ID=client, REVERSED_CLIENT_ID=scheme, EXTRA="discard")
        self.assertEqual(settings(data), f"KCV_GOOGLE_CLIENT = {client}\nKCV_GOOGLE_SCHEME = {scheme}\n")
        for field in ("PROJECT_ID", "BUNDLE_ID", "CLIENT_ID", "REVERSED_CLIENT_ID"):
            with self.assertRaises(ValueError):
                settings({**data, field: "unrelated"})


if __name__ == "__main__":
    unittest.main()
