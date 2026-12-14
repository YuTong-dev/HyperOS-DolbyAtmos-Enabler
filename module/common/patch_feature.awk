# HyperOS-DolbyAtmos-Enabler — POSIX/BusyBox AWK feature XML patcher
# Ensures <bool name="support_dolby">true</bool> is set in HyperOS device_features/*.xml.
# Idempotent: running on an already-patched XML produces byte-identical output.
# Never modifies other tags such as support_dolby_version_brighten.

BEGIN {
    found = 0
}

{
    line = $0

    # Match exact name="support_dolby" (or single-quoted) inside a <bool ...> element
    if (line ~ /<bool[ \t]+[^>]*name=["\x27]support_dolby["\x27][^>]*>[^<]*<\/bool>/) {
        found = 1
        sub(/>[ \t]*false[ \t]*<\/bool>/, ">true</bool>", line)
        sub(/>[ \t]*0[ \t]*<\/bool>/, ">true</bool>", line)
        print line
        next
    }

    # If support_dolby was missing altogether, inject cleanly before </features>
    if (!found && line ~ /<\/features>/) {
        print "    <!--whether the device supports dolby (enabled by HyperOS-DolbyAtmos-Enabler)-->"
        print "    <bool name=\"support_dolby\">true</bool>"
        found = 1
    }

    print line
}
