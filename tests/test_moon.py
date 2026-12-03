from datetime import date
from agenda.moon import phase_name


def test_known_lunar_dates():
    assert phase_name(date(2024, 4, 8)) == "new"
    assert phase_name(date(2024, 4, 15)) == "first-quarter"
    assert phase_name(date(2024, 4, 23)) == "full"
    assert phase_name(date(2024, 5, 1)) == "last-quarter"
