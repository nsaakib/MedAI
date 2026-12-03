"""Only deployer-controlled raster basemap settings are sent to the app.

A tile key in the URL is visible to every client. Restrict it at the provider
and never reuse a routing, geocoding or account key here.
"""
import os
import re
from urllib.parse import urlsplit


def map_config():
    value=os.getenv('MEDAI_TILE_URL','').strip()
    credit=os.getenv('MEDAI_TILE_ATTRIBUTION','').strip()
    try:
        uri=urlsplit(value)
        if (uri.scheme=='https' and uri.hostname and not (uri.username or uri.password or uri.fragment)
            and re.fullmatch(r'(?:api_key=[A-Za-z0-9_-]{8,100})?',uri.query)
            and all(k in uri.path for k in ('{z}','{x}','{y}')) and 2<len(credit)<=180):
            return {'tiles':value,'attribution':credit}
    except ValueError:
        pass
    return {'tiles':None,'attribution':None}
