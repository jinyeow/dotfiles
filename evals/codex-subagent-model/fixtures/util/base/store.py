"""User store. Unchanged by this change."""

_USERS = {1: {"name": "ada lovelace"}, 2: {"name": "alan turing"}}


def get_user(uid):
    """Return the user dict for uid, or None when there is no such user."""
    return _USERS.get(uid)


DEFAULT_SETTINGS = {"theme": "light", "page_size": 20}
