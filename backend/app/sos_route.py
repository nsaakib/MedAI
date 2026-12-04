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


def pickup_table(base, vehicles, pickup):
    """Road distance (m) and free-flow time (s) from each located vehicle to the pickup.

    Free-flow times underestimate Dhaka traffic, so callers rank by distance and
    never show the time to people as an ETA."""
    points = [vehicle['location'] for vehicle in vehicles] + [pickup]
    coordinates = ';'.join(f"{p['lng']:.6f},{p['lat']:.6f}" for p in points)
    try:
        response = httpx.get(f'{base}/table/v1/driving/{coordinates}',
                             params={'sources':';'.join(map(str,range(len(vehicles)))),
                                     'destinations':str(len(vehicles)),'annotations':'distance,duration'},
                             timeout=2,follow_redirects=False)
        response.raise_for_status()
        data=response.json()
        distances,durations=data['distances'],data['durations']
        if len(distances)!=len(vehicles) or len(durations)!=len(vehicles): return {}
        result={}
        for vehicle,metres,seconds in zip(vehicles,distances,durations):
            metres,seconds=metres[0],seconds[0]
            if all(isinstance(x,(int,float)) and math.isfinite(x) and x>=0 for x in (metres,seconds)):
                result[vehicle['id'],vehicle['location_recorded']]=(metres,seconds)
        return result
    except (httpx.HTTPError,ValueError,KeyError,IndexError,TypeError):
        return {}
