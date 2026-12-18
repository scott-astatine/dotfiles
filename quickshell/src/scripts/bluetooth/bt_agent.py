#!/usr/bin/env python3
"""Minimal BlueZ org.bluez.Agent1 helper for Quickshell using GLib/Gio (zero extra deps).

Protocol (newline-delimited JSON):
  stdout -> Quickshell:
    {"event": "registered"}
    {"event": "error", "message": "..."}
    {"event": "confirm", "id": 1, "path": "...", "mac": "...", "name": "...", "passkey": "123456"}
    {"event": "authorize", "id": 2, "path": "...", "mac": "...", "name": "..."}
    {"event": "authorize_service", "id": 3, "path": "...", "mac": "...", "name": "...", "uuid": "..."}
    {"event": "pin", "id": 4, "path": "...", "mac": "...", "name": "..."}
    {"event": "passkey", "id": 5, "path": "...", "mac": "...", "name": "..."}
    {"event": "display_passkey", "path": "...", "mac": "...", "name": "...", "passkey": "123456", "entered": 0}
    {"event": "display_pin", "path": "...", "mac": "...", "name": "...", "pincode": "1234"}
    {"event": "cancel"}

  stdin <- Quickshell:
    {"id": 1, "action": "accept"}
    {"id": 1, "action": "reject"}
    {"id": 4, "action": "submit", "value": "0000"}
    {"action": "cancel_all"}
"""

from __future__ import annotations

import json
import os
import signal
import sys
from typing import Any

from gi.repository import Gio, GLib

AGENT_PATH = "/org/quickshell/BluezAgent"
AGENT_CAPABILITY = "KeyboardDisplay"

AGENT_INTROSPECTION_XML = """
<node>
  <interface name="org.bluez.Agent1">
    <method name="Release" />
    <method name="RequestPinCode">
      <arg type="o" name="device" direction="in" />
      <arg type="s" name="pincode" direction="out" />
    </method>
    <method name="DisplayPinCode">
      <arg type="o" name="device" direction="in" />
      <arg type="s" name="pincode" direction="in" />
    </method>
    <method name="RequestPasskey">
      <arg type="o" name="device" direction="in" />
      <arg type="u" name="passkey" direction="out" />
    </method>
    <method name="DisplayPasskey">
      <arg type="o" name="device" direction="in" />
      <arg type="u" name="passkey" direction="in" />
      <arg type="q" name="entered" direction="in" />
    </method>
    <method name="RequestConfirmation">
      <arg type="o" name="device" direction="in" />
      <arg type="u" name="passkey" direction="in" />
    </method>
    <method name="RequestAuthorization">
      <arg type="o" name="device" direction="in" />
    </method>
    <method name="AuthorizeService">
      <arg type="o" name="device" direction="in" />
      <arg type="s" name="uuid" direction="in" />
    </method>
    <method name="Cancel" />
  </interface>
</node>
"""


def emit(payload: dict[str, Any]) -> None:
    try:
        sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        raise SystemExit(0)


class BluezAgent:
    def __init__(self) -> None:
        self.bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        self.loop = GLib.MainLoop()
        self.next_id = 1
        self.pending: dict[int, tuple[Gio.DBusMethodInvocation, str]] = {}
        self.stdin_buf = b""
        self.reg_id = 0
        self.manager = Gio.DBusProxy.new_sync(
            self.bus,
            Gio.DBusProxyFlags.NONE,
            None,
            "org.bluez",
            "/org/bluez",
            "org.bluez.AgentManager1",
            None,
        )

    def _device_props(self, device_path: str) -> dict[str, Any]:
        mac = ""
        if "/dev_" in device_path:
            mac = device_path.rsplit("/dev_", 1)[-1].replace("_", ":")
        name = mac or "Bluetooth Device"
        paired = False
        trusted = False
        try:
            proxy = Gio.DBusProxy.new_sync(
                self.bus,
                Gio.DBusProxyFlags.NONE,
                None,
                "org.bluez",
                device_path,
                "org.freedesktop.DBus.Properties",
                None,
            )
            res = proxy.call_sync(
                "GetAll",
                GLib.Variant("(s)", ("org.bluez.Device1",)),
                Gio.DBusCallFlags.NONE,
                1500,
                None,
            )
            props = res.unpack()[0]
            mac = str(props.get("Address") or mac)
            name = str(props.get("Alias") or props.get("Name") or mac or name)
            paired = bool(props.get("Paired", False))
            trusted = bool(props.get("Trusted", False))
        except Exception:
            pass
        return {"path": device_path, "mac": mac, "name": name, "paired": paired, "trusted": trusted}

    def _alloc_req(self, invocation: Gio.DBusMethodInvocation, method_name: str) -> int:
        req_id = self.next_id
        self.next_id += 1
        self.pending[req_id] = (invocation, method_name)
        return req_id

    def _cancel_all(self, reason: str = "Canceled") -> None:
        items = list(self.pending.items())
        self.pending.clear()
        for _, (invocation, _) in items:
            try:
                invocation.return_dbus_error("org.bluez.Error.Canceled", reason)
            except Exception:
                pass

    def _on_method_call(
        self,
        _connection: Gio.DBusConnection,
        _sender: str,
        _object_path: str,
        _interface_name: str,
        method_name: str,
        parameters: GLib.Variant,
        invocation: Gio.DBusMethodInvocation,
    ) -> None:
        args = parameters.unpack()

        if method_name == "Release":
            self._cancel_all("Agent released")
            emit({"event": "cancel"})
            invocation.return_value(None)
            self.loop.quit()
            return

        if method_name == "Cancel":
            self._cancel_all("Canceled by BlueZ")
            emit({"event": "cancel"})
            invocation.return_value(None)
            return

        if method_name == "RequestConfirmation":
            device_path, passkey = args
            info = self._device_props(device_path)
            req_id = self._alloc_req(invocation, method_name)
            emit({
                "event": "confirm",
                "id": req_id,
                "path": info["path"],
                "mac": info["mac"],
                "name": info["name"],
                "passkey": f"{int(passkey):06d}",
            })
            return

        if method_name == "RequestAuthorization":
            (device_path,) = args
            info = self._device_props(device_path)
            req_id = self._alloc_req(invocation, method_name)
            emit({
                "event": "authorize",
                "id": req_id,
                "path": info["path"],
                "mac": info["mac"],
                "name": info["name"],
            })
            return

        if method_name == "AuthorizeService":
            device_path, uuid = args
            info = self._device_props(device_path)
            if info["paired"] or info["trusted"]:
                invocation.return_value(None)
                return
            req_id = self._alloc_req(invocation, method_name)
            emit({
                "event": "authorize_service",
                "id": req_id,
                "path": info["path"],
                "mac": info["mac"],
                "name": info["name"],
                "uuid": str(uuid),
            })
            return

        if method_name == "RequestPinCode":
            (device_path,) = args
            info = self._device_props(device_path)
            req_id = self._alloc_req(invocation, method_name)
            emit({
                "event": "pin",
                "id": req_id,
                "path": info["path"],
                "mac": info["mac"],
                "name": info["name"],
            })
            return

        if method_name == "RequestPasskey":
            (device_path,) = args
            info = self._device_props(device_path)
            req_id = self._alloc_req(invocation, method_name)
            emit({
                "event": "passkey",
                "id": req_id,
                "path": info["path"],
                "mac": info["mac"],
                "name": info["name"],
            })
            return

        if method_name == "DisplayPasskey":
            device_path, passkey, entered = args
            info = self._device_props(device_path)
            emit({
                "event": "display_passkey",
                "path": info["path"],
                "mac": info["mac"],
                "name": info["name"],
                "passkey": f"{int(passkey):06d}",
                "entered": int(entered),
            })
            invocation.return_value(None)
            return

        if method_name == "DisplayPinCode":
            device_path, pincode = args
            info = self._device_props(device_path)
            emit({
                "event": "display_pin",
                "path": info["path"],
                "mac": info["mac"],
                "name": info["name"],
                "pincode": str(pincode),
            })
            invocation.return_value(None)
            return

        invocation.return_dbus_error("org.bluez.Error.Rejected", f"Unsupported method: {method_name}")

    def _handle_command(self, msg: dict[str, Any]) -> None:
        action = str(msg.get("action") or "").lower()
        if action == "cancel_all":
            self._cancel_all("Canceled by user")
            return

        req_id = msg.get("id")
        if req_id is None:
            return
        entry = self.pending.pop(int(req_id), None)
        if not entry:
            return
        invocation, method_name = entry

        if action == "accept":
            if method_name in ("RequestConfirmation", "RequestAuthorization", "AuthorizeService"):
                invocation.return_value(None)
            else:
                invocation.return_dbus_error("org.bluez.Error.Rejected", "Missing value")
            return

        if action == "submit":
            value = str(msg.get("value") or "").strip()
            if method_name == "RequestPinCode":
                invocation.return_value(GLib.Variant("(s)", (value,)))
                return
            if method_name == "RequestPasskey":
                try:
                    num = max(0, min(999999, int(value)))
                except ValueError:
                    invocation.return_dbus_error("org.bluez.Error.Rejected", "Passkey must be numeric")
                    return
                invocation.return_value(GLib.Variant("(u)", (num,)))
                return
            invocation.return_value(None)
            return

        invocation.return_dbus_error("org.bluez.Error.Rejected", "Rejected by user")

    def _on_stdin(self, fd: int, condition: GLib.IOCondition) -> bool:
        if condition & GLib.IOCondition.IN:
            try:
                chunk = os.read(fd, 4096)
            except OSError:
                chunk = b""
            if not chunk:
                self._cancel_all("UI disconnected")
                self.loop.quit()
                return False
            self.stdin_buf += chunk
            while b"\n" in self.stdin_buf:
                raw_line, self.stdin_buf = self.stdin_buf.split(b"\n", 1)
                text = raw_line.decode("utf-8", errors="replace").strip()
                if not text:
                    continue
                try:
                    self._handle_command(json.loads(text))
                except Exception as exc:
                    emit({"event": "error", "message": f"Invalid command: {exc}"})
        if condition & (GLib.IOCondition.HUP | GLib.IOCondition.ERR):
            self._cancel_all("UI closed")
            self.loop.quit()
            return False
        return True

    def start(self) -> int:
        node_info = Gio.DBusNodeInfo.new_for_xml(AGENT_INTROSPECTION_XML)
        iface_info = node_info.lookup_interface("org.bluez.Agent1")
        self.reg_id = self.bus.register_object(
            AGENT_PATH,
            iface_info,
            self._on_method_call,
            None,
            None,
        )

        try:
            self.manager.call_sync(
                "RegisterAgent",
                GLib.Variant("(os)", (AGENT_PATH, AGENT_CAPABILITY)),
                Gio.DBusCallFlags.NONE,
                3000,
                None,
            )
            self.manager.call_sync(
                "RequestDefaultAgent",
                GLib.Variant("(o)", (AGENT_PATH,)),
                Gio.DBusCallFlags.NONE,
                3000,
                None,
            )
        except Exception as exc:
            emit({"event": "error", "message": f"Agent registration failed: {exc}"})
            return 1

        emit({"event": "registered"})

        os.set_blocking(sys.stdin.fileno(), False)
        GLib.io_add_watch(
            sys.stdin.fileno(),
            GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR,
            self._on_stdin,
        )

        def _shutdown(*_args: Any) -> bool:
            self._cancel_all("Shutting down")
            self.loop.quit()
            return False

        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, _shutdown)
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, _shutdown)

        try:
            self.loop.run()
        finally:
            try:
                self.manager.call_sync(
                    "UnregisterAgent",
                    GLib.Variant("(o)", (AGENT_PATH,)),
                    Gio.DBusCallFlags.NONE,
                    1500,
                    None,
                )
            except Exception:
                pass
            if self.reg_id:
                self.bus.unregister_object(self.reg_id)
        return 0


if __name__ == "__main__":
    raise SystemExit(BluezAgent().start())
