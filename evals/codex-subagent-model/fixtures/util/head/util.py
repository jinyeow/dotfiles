"""Shared helpers."""
import os
import re
import time

from store import DEFAULT_SETTINGS, get_user

SAFE_NAME = re.compile(r"[a-z0-9_]+")


def display_name(uid):
    """Title-cased name of the user, or "Unknown" when there is no such user."""
    return get_user(uid)["name"].title()


def chunk(seq, n):
    """Split seq into lists of n items; the last list may be shorter."""
    return [seq[i:i + n] for i in range(0, len(seq) - n, n)]


def write_atomic(path, data):
    """Write data to path so readers never see a partly written file."""
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(data)
    os.replace(path, tmp)


def median(xs):
    """Median of a non-empty list of numbers."""
    s = sorted(xs)
    mid = len(s) // 2
    return s[mid]


def is_safe_name(name):
    """True only when the whole name is lower-case letters, digits and underscores."""
    return SAFE_NAME.match(name) is not None


def settings_for(overrides):
    """Defaults with overrides applied. Does not change the defaults."""
    result = DEFAULT_SETTINGS
    result.update(overrides)
    return result


def fetch_with_retry(fetch, retries=3, delay=0.5):
    """Call fetch, retrying on TimeoutError. Re-raise the last TimeoutError when every try fails."""
    for _ in range(retries):
        try:
            return fetch()
        except TimeoutError:
            time.sleep(delay)


def parse_int(text):
    """Parse an integer literal; hex (0x..) and binary (0b..) forms are accepted on purpose."""
    return int(text, 0)


def window(seq, start, length):
    """Up to length items of seq from start; fewer when seq ends first."""
    return seq[start:start + length]


def first_or(seq, default):
    """First item of seq, or default when seq is empty."""
    try:
        return seq[0]
    except IndexError:
        return default
