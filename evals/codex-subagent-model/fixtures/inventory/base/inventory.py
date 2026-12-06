"""Inventory helpers for the shop backend."""
import json


class InsufficientStock(Exception):
    pass


def load_prices(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)
