"""Road geometry for an active SOS assignment, using a deployer-operated router."""

import math
import os
from urllib.parse import urlsplit

import httpx


def routing_base(sandbox):
    return provider_base('ROUTING', sandbox)


def provider_base(service, sandbox):
    prefix = 'MEDAI_SOS_SANDBOX_' if sandbox else 'MEDAI_SOS_'
    value = os.getenv(prefix+service+'_URL', '').strip()
    try:
        url = urlsplit(value)
        # Plain http only for a service on this same machine, such as local OSRM.
        local = url.hostname in ('127.0.0.1', 'localhost', '::1')
        if ((url.scheme == 'https' or (url.scheme == 'http' and local)) and url.hostname and not
                (url.username or url.password or url.query or url.fragment)):
            return value.rstrip('/')
    except ValueError:
        pass
    return None


def search_pickup(base, query):
    response = httpx.get(f'{base}/search',params={'q':query,'format':'jsonv2',
                         'countrycodes':'bd','limit':5},timeout=3,follow_redirects=False)
    response.raise_for_status()
    matches=[]
    for row in response.json()[:5]:
        lat,lng=float(row['lat']),float(row['lon'])
        if -90 <= lat <= 90 and -180 <= lng <= 180:
            matches.append({'address':str(row['display_name'])[:220],'lat':lat,'lng':lng})
    return matches


def road_to_pickup(base, location, pickup):
    coordinates = ';'.join(f"{point['lng']:.6f},{point['lat']:.6f}" for point in (location, pickup))
    try:
        response = httpx.get(f'{base}/route/v1/driving/{coordinates}',
                             params={'overview': 'simplified', 'geometries': 'geojson',
                                     'steps': 'false', 'radiuses': '250;250'},
                             timeout=3, follow_redirects=False)
        response.raise_for_status()
        route = response.json()['routes'][0]
        coordinates = route['geometry']['coordinates']
        if 2 <= len(coordinates) <= 5000 and all(
                -180 <= lng <= 180 and -90 <= lat <= 90 for lng, lat in coordinates):
            result = {'points': [{'lat': lat, 'lng': lng} for lng, lat in coordinates]}
            for key, source in (('distance_m', 'distance'), ('duration_s', 'duration')):
                value = route.get(source)
                if isinstance(value, (int, float)) and math.isfinite(value) and value >= 0:
                    result[key] = round(value)
            return result
    except (httpx.HTTPError, ValueError, KeyError, IndexError, TypeError):
        pass
    return {'points': []}


def pickup_durations(base, vehicles, pickup):
    points = [vehicle['location'] for vehicle in vehicles] + [pickup]
    coordinates = ';'.join(f"{p['lng']:.6f},{p['lat']:.6f}" for p in points)
    try:
        response = httpx.get(f'{base}/table/v1/driving/{coordinates}',
                             params={'sources':';'.join(map(str,range(len(vehicles)))),
                                     'destinations':str(len(vehicles)),'annotations':'duration'},
                             timeout=2,follow_redirects=False)
        response.raise_for_status()
        durations=response.json()['durations']
        if len(durations)!=len(vehicles): return {}
        return {(vehicle['id'],vehicle['location_recorded']):row[0]
                for vehicle,row in zip(vehicles,durations)
                if row[0] is not None and math.isfinite(row[0]) and row[0]>=0}
    except (httpx.HTTPError,ValueError,KeyError,IndexError,TypeError):
        return {}
