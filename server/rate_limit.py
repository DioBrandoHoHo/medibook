"""Giới hạn lượt hỏi theo uid: N câu / ngày và M câu / phút (lưu trong bộ nhớ)."""

from __future__ import annotations

import threading
import time
from collections import deque
from datetime import date


class RateLimited(Exception):
    def __init__(self, limit: int, scope: str):
        super().__init__(f"rate limited ({scope})")
        self.limit = limit
        self.scope = scope  # "day" | "minute"


class RateLimiter:
    def __init__(self, daily_limit: int = 30, minute_limit: int = 5, clock=time.time, today=date.today):
        self.daily_limit = daily_limit
        self.minute_limit = minute_limit
        self._clock = clock
        self._today = today
        self._lock = threading.Lock()
        self._daily: dict[str, tuple[date, int]] = {}
        self._recent: dict[str, deque[float]] = {}

    def check(self, uid: str) -> None:
        """Ghi nhận một lượt hỏi; vượt giới hạn -> RateLimited."""
        with self._lock:
            now = self._clock()
            today = self._today()
            day, count = self._daily.get(uid, (today, 0))
            if day != today:
                count = 0
            if count >= self.daily_limit:
                raise RateLimited(self.daily_limit, "day")

            recent = self._recent.setdefault(uid, deque())
            while recent and now - recent[0] >= 60:
                recent.popleft()
            if len(recent) >= self.minute_limit:
                raise RateLimited(self.minute_limit, "minute")

            recent.append(now)
            self._daily[uid] = (today, count + 1)

    def remaining(self, uid: str) -> int:
        with self._lock:
            day, count = self._daily.get(uid, (self._today(), 0))
            if day != self._today():
                return self.daily_limit
            return max(0, self.daily_limit - count)
