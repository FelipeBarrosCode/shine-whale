"""Use Sunshine's authenticated management API without publishing its port."""
import base64
from contextlib import closing
import getpass
import http.client
import json
import os
from pathlib import Path
import pwd
import re
import ssl
import sys

ADDRESS = "127.0.0.1"
PORT = 47990
CERT = Path("/opt/noland/runtime/session/credentials/cacert.pem")


def request(path, username, password, data):
    cert = ssl.PEM_cert_to_DER_cert(CERT.read_text())
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    tls.check_hostname = False
    tls.verify_mode = ssl.CERT_NONE
    headers = {
        "Authorization": "Basic " + base64.b64encode(f"{username}:{password}".encode()).decode(),
        "Content-Type": "application/json",
        "Origin": f"https://{ADDRESS}:{PORT}",
    }
    with closing(http.client.HTTPSConnection(ADDRESS, PORT, timeout=5, context=tls)) as connection:
        connection.connect()
        # Authenticate the exact local Sunshine leaf before sending credentials.
        if connection.sock.getpeercert(binary_form=True) != cert:
            raise ssl.SSLError("Sunshine certificate changed")
        connection.request("POST", path, json.dumps(data), headers)
        response = connection.getresponse()
        body = response.read(4097)
        return response.status == 200 and len(body) <= 4096 and json.loads(body).get("status") is True


def main():
    if sys.argv[1:] not in (["init"], ["pin"]):
        sys.exit("Usage: pair.py init|pin")
    if os.geteuid() != pwd.getpwnam("noland-stream").pw_uid or not sys.stdin.isatty():
        sys.exit("Run interactively inside the container as noland-stream.")
    username = input("Sunshine username: ").strip()
    if not username or ":" in username:
        sys.exit("Enter a nonempty username without a colon.")
    password = getpass.getpass("Sunshine password: ")
    if not password:
        sys.exit("Enter a nonempty password.")
    if sys.argv[1] == "init":
        if password != getpass.getpass("Confirm password: "):
            sys.exit("Passwords did not match.")
        ok = request("/api/password", username, password, {
            "currentUsername": "", "currentPassword": "", "newUsername": username,
            "newPassword": password, "confirmNewPassword": password,
        })
        if not ok:
            sys.exit("Sunshine did not initialize credentials. Existing credentials were left in place.")
    else:
        pin = getpass.getpass("PIN displayed by Moonlight: ")
        if not re.fullmatch(r"[0-9]{4}", pin):
            sys.exit("Enter a four-digit Moonlight PIN.")
        ok = request("/api/pin", username, password, {"pin": pin, "name": "Shine Whale client"})
        if not ok:
            sys.exit("Sunshine did not accept the PIN. Check the credentials and pending pairing.")
    print("Sunshine accepted the request.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, http.client.HTTPException):
        sys.exit("Could not complete the private Sunshine request.")
