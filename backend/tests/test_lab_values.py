"""Lab values read from report text: impossible numbers are never charted."""
from app.health_statistics import extract


def test_misread_hemoglobin_is_dropped():
    # "7.0" read as "70": no human has 70 g/dL hemoglobin.
    assert [p['metric'] for p in extract('Hemoglobin 70 g/dL\nWBC 7,500 /cumm')] == ['wbc']


def test_normal_values_are_kept():
    values = {p['metric']: p['value'] for p in extract('Hemoglobin 12.5 g/dL\nGlucose 110 mg/dL')}
    assert values == {'hemoglobin': 12.5, 'glucose': 110.0}
