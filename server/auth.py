"""Xác thực Firebase ID token gửi trong header Authorization: Bearer <token>."""

from __future__ import annotations

import logging
import os

log = logging.getLogger("medibook.auth")


class AuthError(Exception):
    pass


class FirebaseVerifier:
    """Kiểm tra token bằng Firebase Admin SDK.

    DEV_AUTH=1 (chỉ dùng trên máy mình) cho phép token dạng "dev-<uid>" để thử bằng curl.
    """

    def __init__(self, credentials_path: str | None, dev_auth: bool = False):
        self.dev_auth = dev_auth
        self._app = None
        self._error: str | None = None
        if credentials_path and os.path.exists(credentials_path):
            try:
                import firebase_admin
                from firebase_admin import credentials

                self._app = firebase_admin.initialize_app(credentials.Certificate(credentials_path))
            except Exception as e:  # noqa: BLE001
                self._error = f"Không khởi tạo được Firebase Admin: {type(e).__name__}"
                log.error(self._error)
        else:
            self._error = "Chưa có file FIREBASE_CREDENTIALS"
            log.warning("%s – mọi token Firebase sẽ bị từ chối%s", self._error,
                        " (DEV_AUTH đang bật)" if dev_auth else "")

    @property
    def ready(self) -> bool:
        return self._app is not None

    def verify(self, authorization: str | None) -> str:
        """Trả về uid; sai / hết hạn -> AuthError."""
        if not authorization or not authorization.startswith("Bearer "):
            raise AuthError("missing token")
        token = authorization[len("Bearer "):].strip()
        if not token:
            raise AuthError("missing token")
        if self.dev_auth and token.startswith("dev-") and len(token) > 4:
            return token[4:][:128]
        if self._app is None:
            raise AuthError(self._error or "firebase not configured")
        try:
            from firebase_admin import auth

            decoded = auth.verify_id_token(token, app=self._app)
        except Exception as e:  # noqa: BLE001 – token sai, hết hạn, bị thu hồi…
            raise AuthError(type(e).__name__) from e
        uid = decoded.get("uid")
        if not uid:
            raise AuthError("no uid")
        return uid
