import hashlib
import hmac
import os
import secrets
from pathlib import Path

HANDLE_LENGTH = 24


def load_secret(db_path=None):
    env_secret = os.environ.get("HARFSEL_HANDLE_SECRET", "").strip()
    if env_secret:
        return env_secret.encode("utf-8")
    if db_path and str(db_path) != ":memory:" and not str(db_path).startswith("file:"):
        secret_path = Path(db_path).resolve().parent / "handle.key"
        if secret_path.exists():
            data = secret_path.read_bytes().strip()
            if data:
                return data
        secret_path.parent.mkdir(parents=True, exist_ok=True)
        token = secrets.token_hex(32).encode("ascii")
        try:
            fd = os.open(str(secret_path), os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            try:
                os.write(fd, token)
            finally:
                os.close(fd)
            os.chmod(secret_path, 0o600)
            return token
        except FileExistsError:
            data = secret_path.read_bytes().strip()
            if data:
                return data
    return secrets.token_bytes(32)


def player_id(secret, device_id):
    return hmac.new(secret, ("player:" + device_id).encode("utf-8"), hashlib.sha256).hexdigest()[:HANDLE_LENGTH]


def bot_id(secret, name):
    return hmac.new(secret, ("bot:" + name).encode("utf-8"), hashlib.sha256).hexdigest()[:HANDLE_LENGTH]


def masked_nickname(handle):
    return f"Oyuncu{int(handle[:8], 16) % 10000:04d}"
