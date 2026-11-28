"""Xác thực Firebase ID token gửi trong header Authorization: Bearer <token>.

Hai cách, tự chọn theo cấu hình:
1. Có FIREBASE_CREDENTIALS (file service account) -> Firebase Admin SDK (biết cả token bị thu hồi).
2. Không có -> chỉ cần mã dự án (FIREBASE_PROJECT_ID, mặc định đọc từ android/app/google-services.json).
   Kiểm tra chữ ký token bằng khoá CÔNG KHAI của Google + hạn dùng + dự án + người phát hành.
   Không cần giữ file bí mật nào.
"""

from __future__ import annotations

import json
import logging
import os
from pathlib import Path

log = logging.getLogger("medibook.auth")

GOOGLE_SERVICES = Path(__file__).resolve().parent.parent / "android" / "app" / "google-services.json"


class AuthError(Exception):
    pass


def project_id_from_google_services(path: Path = GOOGLE_SERVICES) -> str | None:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data["project_info"]["project_id"] or None
    except Exception:  # noqa: BLE001 – thiếu file / sai định dạng
        return None


class FirebaseVerifier:
    """DEV_AUTH=1 (chỉ dùng trên máy mình) cho phép thêm token dạng "dev-<uid>" để thử bằng curl."""

    def __init__(self, credentials_path: str | None, dev_auth: bool = False,
                 project_id: str | None = None):
        self.dev_auth = dev_auth
        self.project_id = project_id
        self._app = None
        self._request = None
        self.method = "none"

        if credentials_path and os.path.exists(credentials_path):
            try:
                import firebase_admin
                from firebase_admin import credentials

                self._app = firebase_admin.initialize_app(credentials.Certificate(credentials_path))
                self.method = "service-account"
            except Exception as e:  # noqa: BLE001
                log.error("Không khởi tạo được Firebase Admin: %s", type(e).__name__)

        if self._app is None and project_id:
            import google.auth.transport.requests
            import requests

            # Session giữ cache khoá công khai giữa các lần gọi.
            self._request = google.auth.transport.requests.Request(session=requests.Session())
            self.method = "project-id"

        if self.method == "none":
            log.warning("Chưa có FIREBASE_CREDENTIALS hay FIREBASE_PROJECT_ID – mọi token Firebase bị từ chối%s",
                        " (DEV_AUTH đang bật)" if dev_auth else "")
        else:
            log.info("Xác thực token bằng: %s", self.method)

    @property
    def ready(self) -> bool:
        return self.method != "none"

    def verify(self, authorization: str | None) -> str:
        """Trả về uid; sai / hết hạn -> AuthError."""
        if not authorization or not authorization.startswith("Bearer "):
            raise AuthError("missing token")
        token = authorization[len("Bearer "):].strip()
        if not token:
            raise AuthError("missing token")
        if self.dev_auth and token.startswith("dev-") and len(token) > 4:
            return token[4:][:128]

        try:
            if self._app is not None:
                from firebase_admin import auth

                claims = auth.verify_id_token(token, app=self._app)
            elif self._request is not None:
                from google.oauth2 import id_token

                claims = id_token.verify_firebase_token(
                    token, self._request, audience=self.project_id, clock_skew_in_seconds=10)
            else:
                raise AuthError("firebase not configured")
        except AuthError:
            raise
        except Exception as e:  # noqa: BLE001 – token sai, hết hạn, sai dự án…
            raise AuthError(type(e).__name__) from e

        uid = (claims or {}).get("uid") or (claims or {}).get("sub")
        if not uid:
            raise AuthError("no uid")
        return uid
