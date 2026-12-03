from datetime import date
from agenda.grid import month_grid_range, weeks_in_grid


def test_december_2026_is_five_weeks():
    start, end = month_grid_range(date(2026, 12, 2))
    assert start == date(2026, 11, 29)
    assert end == date(2027, 1, 2)
    assert weeks_in_grid(start, end) == 5


def test_august_2026_is_six_weeks():
    start, end = month_grid_range(date(2026, 8, 15))
    assert start == date(2026, 7, 26)
    assert end == date(2026, 9, 5)
    assert weeks_in_grid(start, end) == 6


def test_month_starting_sunday_stays_in_its_week():
    start, end = month_grid_range(date(2026, 11, 1))
    assert start == date(2026, 11, 1)
    assert end == date(2026, 12, 5)
