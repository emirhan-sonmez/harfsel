from dataclasses import dataclass

MASK64 = 0xFFFFFFFFFFFFFFFF


@dataclass(frozen=True)
class SeededRandom:
    state: int

    def next(self) -> tuple[int, "SeededRandom"]:
        new_state = (self.state + 0x9E3779B97F4A7C15) & MASK64
        z = new_state
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK64
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK64
        value = (z ^ (z >> 31)) & MASK64
        return value, SeededRandom(new_state)

    def pick(self, count: int) -> tuple[int, "SeededRandom"]:
        if count <= 0:
            raise ValueError("count must be positive")
        value, rng = self.next()
        return value % count, rng

    def permutation(self, n: int) -> tuple[tuple[int, ...], "SeededRandom"]:
        if n <= 0:
            return (), self
        result = list(range(n))
        if n == 1:
            return (0,), self
        rng = self
        i = n - 1
        while i > 0:
            value, rng = rng.next()
            j = value % (i + 1)
            result[i], result[j] = result[j], result[i]
            i -= 1
        return tuple(result), rng
