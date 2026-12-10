#!/bin/bash
# S20P / Padavanonly 6.6 compatibility. Run from the OpenWrt source root.
set -euo pipefail
[[ "$WRT_CONFIG" == S20P-* && "$WRT_SOURCE" == padavanonly/immortalwrt-mt798x-6.6 ]] || exit 0

case "$1" in
prepare)
    # Remove invalid self-dependency edges from the generated Kconfig and
    # avoid mutual Kconfig constraints between packages that provide the
    # same virtual capability (for example mihomo-alpha/meta).
    python3 - <<'PY'
from pathlib import Path
p = Path("scripts/package-metadata.pl")
s = p.read_text()
anchor = "\tforeach my $depend (sort keys %$dep) {\n\t\tmy $m = $dep->{$depend};\n\t\t$res .= \"\\t\\t$m $depend\\n\";"
replacement = "\tforeach my $depend (sort keys %$dep) {\n\t\tmy $m = $dep->{$depend};\n\t\tmy $self = \"PACKAGE_$pkgname\";\n\t\tnext if $depend =~ /(?:^|[^A-Za-z0-9_])\\Q$self\\E(?:$|[^A-Za-z0-9_])/;\n\t\t$res .= \"\\t\\t$m $depend\\n\";"
assert s.count(anchor) == 1, "Kconfig dependency output anchor changed"
s = s.replace(anchor, replacement)
start = s.index("sub mconf_conflicts {")
end = s.index("\nsub print_package_config_category", start)
replacement = """sub mconf_conflicts {
\tmy $pkgname = shift;
\tmy $depends = shift;
\tmy $res = "";
\tmy $pkg = $package{$pkgname};
\tmy %provides = map { $_ => 1 } @{$pkg->{provides} || []};

\tforeach my $depend (@$depends) {
\t\tnext unless $package{$depend};
\t\tmy $other = $package{$depend};
\t\tmy $shared_provider = grep { $provides{$_} } @{$other->{provides} || []};
\t\tnext if $shared_provider && $pkgname gt $depend;
\t\tnext if $depend eq $pkgname;
\t\t$res .= "\\t\\tdepends on m || (PACKAGE_$depend != y)\\n";
\t}
\treturn $res;
}
"""
s = s[:start] + replacement + s[end:]
p.write_text(s)
PY
perl -c scripts/package-metadata.pl
# QCA NSS modules are Qualcomm-only and are not part of the MTK S20P platform.
# Keep QModem userspace, LuCI applications, and generic USB modem drivers.
if [ -d package/QModem/driver/nss ]; then
    rm -rf package/QModem/driver/nss
fi
    ;;
settings)
    # Map legacy NN6000 package names to Padavanonly 24.10 equivalents
    # without changing GENERAL.txt or PRIVATE.txt.
    sed -i \
        -e '/^CONFIG_PACKAGE_autocore=y$/d' \
        -e '/^CONFIG_PACKAGE_kmod-usb-xhci=y$/d' \
        -e '/^CONFIG_PACKAGE_kmod-ovpn-backports=y$/d' \
        -e '/^CONFIG_PACKAGE_fullconenat-sonic=y$/d' .config
    cat >> .config <<'EOF'
CONFIG_PACKAGE_autocore-arm=y
CONFIG_PACKAGE_kmod-usb3=y
CONFIG_PACKAGE_kmod-ovpn-dco-v2=y
CONFIG_PACKAGE_iptables-mod-fullconenat=y
CONFIG_PACKAGE_kmod-ipt-fullconenat=y
EOF
    if [[ "$WRT_CONFIG" == S20P-WIFI-YES ]]; then
        # This upstream uses the UCI-generating ucode template, not a
        # legacy set-wireless.sh script. Set all three fields together.
        python3 - <<'PY'
import os, re
from pathlib import Path
p = Path("package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc")
s = p.read_text()
for field, value in (("ssid", os.environ["WRT_SSID"]), ("encryption", "psk2"), ("key", os.environ["WRT_WORD"])):
    if not re.fullmatch(r"[A-Za-z0-9_.-]+", value):
        raise SystemExit("Unsupported character in Wi-Fi default: " + field)
    pattern = r"(?m)^set \S+\." + field + r"='.*'$"
    s, n = re.subn(pattern, lambda m: m.group(0).split("=", 1)[0] + "='" + value + "'", s)
    if n != 1:
        raise SystemExit("Unexpected Wi-Fi template: " + field)
p.write_text(s)
PY
    fi
    ;;
validate)
    # Check the actual defconfig, not the input fragments. Do not silently
    # claim a requested package was installed when Kconfig dropped it.
    python3 - <<'PY'
import os, re
from pathlib import Path
cfg = dict(re.findall(r"^(CONFIG_[\w+.-]+)=(.*)$", Path(".config").read_text(), re.M))
root = Path(os.environ["GITHUB_WORKSPACE"])
requested = {}
private = {}
for name in ("GENERAL.txt", "PRIVATE.txt"):
    for key, value in re.findall(r"^(CONFIG_[\w+.-]+)=(.*)$", (root / "Config" / name).read_text(), re.M):
        requested[key] = value
        if name == "PRIVATE.txt":
            private[key] = value
for key, value in re.findall(r"^(CONFIG_[\w+.-]+)=(.*)$", os.environ.get("WRT_PACKAGE", "").replace(r"\n", "\n"), re.M):
    requested[key] = value
required = [
    "CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_supergateway_s20p",
    "CONFIG_PACKAGE_kmod-mediatek_hnat",
    "CONFIG_PACKAGE_kmod-ipt-nat",
    "CONFIG_PACKAGE_autocore-arm",
    "CONFIG_PACKAGE_kmod-usb3",
    "CONFIG_PACKAGE_kmod-ovpn-dco-v2",
    "CONFIG_PACKAGE_iptables-mod-fullconenat",
    "CONFIG_PACKAGE_kmod-ipt-fullconenat",
    "CONFIG_PACKAGE_luci",
    "CONFIG_PACKAGE_luci-theme-aurora",
]
errors = [k + " expected=y actual=" + cfg.get(k, "unset") for k in required if cfg.get(k) != "y"]
for k in ("CONFIG_PACKAGE_cpufreq", "CONFIG_PACKAGE_luci-app-cpufreq"):
    if cfg.get(k) in ("y", "m"):
        errors.append(k + " unexpectedly enabled")
aliases = {
    "CONFIG_PACKAGE_autocore": ["CONFIG_PACKAGE_autocore-arm"],
    "CONFIG_PACKAGE_kmod-usb-xhci": ["CONFIG_PACKAGE_kmod-usb3"],
    "CONFIG_PACKAGE_kmod-ovpn-backports": ["CONFIG_PACKAGE_kmod-ovpn-dco-v2"],
    "CONFIG_PACKAGE_fullconenat-sonic": ["CONFIG_PACKAGE_iptables-mod-fullconenat", "CONFIG_PACKAGE_kmod-ipt-fullconenat"],
}
missing = [k for k, v in requested.items() if k.startswith("CONFIG_PACKAGE_") and v == "y" and cfg.get(k) != "y" and not all(cfg.get(a) == "y" for a in aliases.get(k, []))]
for k, v in requested.items():
    if k in aliases and v == "y" and all(cfg.get(a) == "y" for a in aliases[k]):
        print("S20P package alias satisfied: " + k + " -> " + ", ".join(aliases[k]))
for k in missing:
    print("::warning::Requested package not built in: " + k + " (" + cfg.get(k, "unset") + ")")
    # Do not spend hours compiling a firmware already known to be missing
    # the user's explicitly selected LuCI apps or primary service packages.
    if k in private and (k.startswith("CONFIG_PACKAGE_luci-app-") or k in {
        "CONFIG_PACKAGE_luci-proto-wireguard", "CONFIG_PACKAGE_node",
        "CONFIG_PACKAGE_node-npm", "CONFIG_PACKAGE_openssh-server",
        "CONFIG_PACKAGE_smartdns", "CONFIG_PACKAGE_vsftpd",
        "CONFIG_PACKAGE_ua3f", "CONFIG_PACKAGE_ttyd", "CONFIG_PACKAGE_wireguard-tools"
    }):
        errors.append("Requested user application missing: " + k)
if requested.get("CONFIG_NODEJS_22") == "y" and cfg.get("CONFIG_NODEJS_22") != "y":
    errors.append("Node.js 22 selection missing")
for k in errors:
    print("::error::" + k)
print("S20P configuration check: %d requested packages not built in, %d critical errors" % (len(missing), len(errors)))
if errors:
    raise SystemExit(1)
PY
    ;;
manifest)
    python3 - <<'PY'
import os, re
from pathlib import Path
target = Path("bin/targets/mediatek/filogic")
images = list(target.glob("*supergateway_s20p*sysupgrade.bin"))
if not images:
    raise SystemExit("S20P sysupgrade image missing")
manifests = list(target.glob("*supergateway_s20p*.manifest"))
if not manifests:
    raise SystemExit("S20P device manifest missing")
for manifest in manifests:
    packages = set(re.findall(r"^(\S+)\s+-\s+", manifest.read_text(), re.M))
    if not packages:
        raise SystemExit("Unrecognized package manifest: " + str(manifest))
    required = {"kmod-mediatek_hnat"}
    forbidden = {"cpufreq", "luci-app-cpufreq"}
    if os.environ["WRT_CONFIG"] == "S20P-WIFI-YES":
        required.update({"kmod-mt7915e", "kmod-mt7986-firmware", "mt7986-wo-firmware", "wpad-openssl"})
    else:
        forbidden.update({"kmod-mt7915e", "kmod-mt_wifi", "kmod-mt7986-firmware",
                          "mt7986-wo-firmware", "wpad-openssl"})
    missing = sorted(required - packages)
    unexpected = sorted(forbidden & packages)
    if missing or unexpected:
        raise SystemExit("S20P manifest mismatch: missing=%s unexpected=%s" % (missing, unexpected))
    print("S20P image and package manifest verified: " + manifest.name)
PY
    ;;
*)
    echo "Usage: $0 prepare|settings|validate|manifest" >&2
    exit 2
    ;;
esac
