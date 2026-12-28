#!/usr/bin/env python3
"""「[Opus 5.6] Puts the widget on a shut down simulated iPhone's Home Screen, in both its sizes, a page each, as the phone」
「[Opus 5.6] itself keeps what a person put there.」

    home.py <the simulated iPhone's id>
"""
import plistlib
import sys
import uuid
from pathlib import Path

APP = "nl.abcd.usagewidget.run"


def widget(size):
    return {
        "allowsExternalSuggestions": False, "allowsSuggestions": False, "bundleIdentifier": APP + ".island",
        "containerBundleIdentifier": APP, "displayIdentifier": str(uuid.uuid4()).upper(), "elementType": "widget",
        "gridSize": size, "iconType": "custom", "uniqueIdentifier": str(uuid.uuid4()).upper(), "widgetIdentifier": "usage",
    }


at = Path.home() / "Library/Developer/CoreSimulator/Devices" / sys.argv[1] / "data/Library/SpringBoard/IconState.plist"
state = plistlib.loads(at.read_bytes())
state["iconLists"] = [[widget("medium"), APP], [widget("large")]]
at.write_bytes(plistlib.dumps(state))
