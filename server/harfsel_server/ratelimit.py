import threading
import time
from collections import deque


class RateLimiter:
    def __init__(self, limit, window_seconds):
        self.limit = limit
        self.window = window_seconds
        self.hits = {}
        self.lock = threading.Lock()

    def allow(self, key, now=None):
        moment = time.monotonic() if now is None else now
        with self.lock:
            queue = self.hits.setdefault(key, deque())
            while queue and moment - queue[0] >= self.window:
                queue.popleft()
            if len(queue) >= self.limit:
                return False
            queue.append(moment)
            if len(self.hits) > 50000:
                self.hits = {k: v for k, v in self.hits.items() if v and moment - v[-1] < self.window}
            return True
