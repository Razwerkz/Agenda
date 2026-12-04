from agenda.calendar_service import CalendarService, normalize_calendar


class FakeCredStore:
    def __init__(self, token=None): self.token = token
    def save_token(self, token): self.token = token
    def load_token(self): return self.token
    def clear_token(self): self.token = None


class FakeRequest:
    def __init__(self, value): self.value = value
    def execute(self): return self.value


class FakeCalendarList:
    def __init__(self, pages): self.pages = pages; self.calls = 0; self.call_kwargs = []
    def list(self, **kwargs):
        self.call_kwargs.append(kwargs)
        page = self.pages[self.calls]; self.calls += 1
        return FakeRequest(page)


class FakeService:
    def __init__(self, pages): self._calendar_list = FakeCalendarList(pages)
    def calendarList(self): return self._calendar_list


def test_calendar_list_paginates_and_normalizes():
    fake_service = FakeService([
        {"items": [{"id": "a", "summary": "Personal", "backgroundColor": "#039be5", "accessRole": "owner"}], "nextPageToken": "p1"},
        {"items": [{"id": "b", "summary": "Holidays", "backgroundColor": "#8e24aa", "accessRole": "reader"}]},
    ])
    service = CalendarService(FakeCredStore("{}"), service_builder=lambda: fake_service)
    calendars = service.list_calendars()
    assert [c["id"] for c in calendars] == ["a", "b"]
    assert calendars[1]["readOnly"] is True
    assert fake_service._calendar_list.call_kwargs[1]["pageToken"] == "p1"


def test_normalize_calendar_defaults():
    cal = normalize_calendar({"id": "x", "accessRole": "freeBusyReader"})
    assert cal["summary"] == "x"
    assert cal["readOnly"] is True
    assert cal["backgroundColor"].startswith("#")


def test_authenticated_flags_follow_token_presence():
    assert CalendarService(FakeCredStore(None), service_builder=lambda: FakeService([])).is_authenticated() is False
    assert CalendarService(FakeCredStore("{}"), service_builder=lambda: FakeService([])).is_authenticated() is True


def test_sign_out_clears_token():
    store = FakeCredStore("{}")
    service = CalendarService(store, service_builder=lambda: FakeService([]))
    service.sign_out()
    assert store.load_token() is None
