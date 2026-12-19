"""Offline end-to-end checks for the Windows companion and its Lua reader."""
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
import json

from lupa.lua51 import LuaRuntime

import SyncAuctions as sync


def check_auction_sync(root):
    stamp = 1_790_000_000_000
    house = {"key": "us-2-111", "region": "us", "grp": 2, "faction": "alliance",
             "snapshot": stamp, "items": 2}
    overview = {
        "house": house, "t": stamp,
        "f": ["flowHours", "ask", "unused", "sure24", "avgListed24", "vol24", "lastSoldT"],
        "items": [{"id": 2589, "o": [23, 21, None, 14, 10, 20, stamp - 7200000]},
                  {"id": 123, "o": [0, 305, None, None, 0, None, None]}],
    }
    index = {"houses": [dict(house, region="eu"), dict(house, faction="neutral"), house]}
    name = "us/normal/alliance"
    rows = sync.market_rows(overview)
    assert rows["2589"] == [21, 20, 14, 10, 23, stamp - 7200000]
    assert rows["123"] == [305, -1, -1, 0, 0, -1]
    for invalid in ([], [overview["items"][0]] * 2, [{"id": 0, "o": []}],
                    [{"id": 1, "o": [23, 100, None, 10, 20, 9, None]}]):
        try:
            sync.market_rows(dict(overview, items=invalid))
        except ValueError:
            pass
        else:
            raise AssertionError("invalid market accepted")

    # Sample once per daily window even if the feed is a minute early.
    daily = {}
    for day in range(9):
        for hour in (0, 1, 14):
            now = stamp + day * (sync.DAY_MS - 60000) + hour * 3600000
            daily = {"time": now, "windows": sync.save_daily_window(daily, now, rows)}
            if day <= 1:
                assert not sync.baseline(daily)
    assert len(daily["windows"]) == 7
    assert sync.baseline(daily) == {"2589": 21}
    daily["windows"][0]["sales"]["rare"] = [1, 23]
    daily["windows"][1]["sales"]["rare"] = [0, 23]
    assert sync.baseline(daily)["rare"] == -2

    with TemporaryDirectory(prefix="miniqol-sync-") as directory:
        target = Path(directory)
        (target / "Auctions").mkdir()
        cache = target / "us.json"
        output = target / "Auctions/MarketSnapshot.lua"
        with patch.object(sync, "fetch", side_effect=[index, overview]) as fetch:
            assert sync.refresh(target, cache, "us")
            assert [c.args[0] for c in fetch.call_args_list] == ["/markets", f"/m/us-2-111?v={stamp}"]
        assert json.loads(cache.read_text())[name]["items"] == rows
        saved = output.read_bytes()
        before = output.stat().st_mtime_ns
        with patch.object(sync, "fetch", return_value=index) as fetch:
            assert sync.refresh(target, cache, "us")
            fetch.assert_called_once_with("/markets")
        assert output.stat().st_mtime_ns == before
        with patch.object(sync, "fetch") as fetch:
            sync.refresh(target, cache, "us", lambda: False)
            fetch.assert_not_called()
        newer = {"houses": [dict(house, snapshot=stamp + 3600000)]}
        with patch.object(sync, "fetch", side_effect=[newer, overview]), patch.object(sync.logging, "warning"):
            assert not sync.refresh(target, cache, "us")
        assert output.read_bytes() == saved
        output.write_text("-- placeholder")
        with patch.object(sync, "fetch", side_effect=OSError("offline")):
            try:
                sync.refresh(target, cache, "us")
            except OSError:
                pass
        assert output.read_bytes() == saved

        # Exercise the generated data with the actual addon in Lua 5.1.
        lua = LuaRuntime(unpack_returned_tuples=True)
        ns = lua.table(db=lua.table(), Auctions=lua.table())
        lua.execute("""
            C_AuctionHouse = {}
            GetRealmName = function() return "" end
            GetServerTime = function() return 1790000045 end
            GetCurrentRegion = function() return 1 end
            UnitFactionGroup = function() return "Alliance" end
            Enum = {GameRule = {PvPRuleset=1, RPRuleset=2, HardcoreRuleset=3}}
            C_GameRules = {IsGameRuleActive = function() return false end}
            BreakUpLargeNumbers = tostring
        """)
        lua.execute(saved, "MiniQoL", ns)
        lua.execute((root / "src/MiniQoL/Auctions/Data.lua").read_bytes(), "MiniQoL", ns)
        assert ns.Auctions.PriceOf(ns.Auctions, "2589")[0] == 21
        assert ns.Auctions.SellPace(ns.Auctions, lua.table(id="2589")) == "~20 sold · 23h observed · fast"
        assert ns.AuctionSnapshot[name]["items"][2589][7] == stamp // 1000 - 7200

        # Drive the tray worker without creating a window or making real requests.
        watcher = sync.Watcher(target / "Wow.exe", target, cache, "us")
        assert watcher.status.updated == output.stat().st_mtime
        changes = []
        watcher.notify = lambda: changes.append(watcher.status.kind)
        ticks = [(None, 0), (42, 3), (42, 3602), (42, 3603), (None, 7300), (42, 7305), (51, 7310)]
        with patch.object(sync, "game_process") as game, patch.object(sync.time, "monotonic") as clock, \
                patch.object(sync, "refresh", return_value=True) as refresh:
            for pid, now in ticks:
                game.return_value, clock.return_value = pid, now
                watcher.poll()
                assert watcher.status.kind == ("active" if pid else "idle")
                assert bool(watcher.status.next_check) == bool(pid)
            assert refresh.call_count == 4 and changes.count("syncing") == 4
            assert watcher.status.checked and watcher.status.updated == output.stat().st_mtime

            # A failure leaves the good snapshot intact. Retry the index after five minutes.
            clock.return_value = 7311
            with patch.object(sync.logging, "exception"):
                refresh.side_effect = OSError("offline")
                watcher.poll(manual=True)
            assert watcher.status.kind == "error" and watcher.next_due == 7611
            refresh.side_effect = None
            clock.return_value = 7611
            watcher.poll()
            assert watcher.status.kind == "active"
            game.return_value = None
            watcher.poll()
            assert watcher.status.kind == "idle"
            refresh.reset_mock()

            def manual_refresh(*args):
                assert watcher.status.kind == "syncing" and args[-1]()
                watcher.refresh_now()
                assert not watcher.wake.is_set(), "ignore repeat clicks during a refresh"
                watcher.stop()
                assert not args[-1](), "exit cancels subsequent market downloads"
                return True

            refresh.side_effect = manual_refresh
            watcher.refresh_now()
            watcher.run()
            refresh.assert_called_once()
            assert watcher.stopping.is_set() and watcher.status.next_check is None
    print("Auction Sync market validation, history, cache recovery, Lua import, scheduling and tray controls passed")
