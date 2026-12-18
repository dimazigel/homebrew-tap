class UnboundDoh < Formula
  desc "Caching DNS resolver with DNS-over-HTTPS forwarding and AdGuard filter lists"
  homepage "https://github.com/dimazigel/unbound-doh"
  url "https://github.com/dimazigel/unbound-doh/archive/19b2c0650c85ab77f777f139a904165efb79cecb.tar.gz"
  version "1.26.4"
  sha256 "160b42760e05e8beb48fdba421edb64255d770c7c03104af723a13e6a8fb1335"
  license "BSD-3-Clause"
  revision 2

  # Pinned to one commit of the fork's doh-adblock-native branch (Unbound
  # with forward-https-upstream and the adblock: clause); bump url and sha256
  # together, and version or a revision so that the change is an upgrade.
  livecheck do
    skip "Pinned to a commit of the doh-adblock-native branch"
  end

  keg_only "it is an alternative build of unbound and must not shadow the unbound formula"

  depends_on "libevent"
  depends_on "libnghttp2"
  depends_on "openssl@4"
  # regex rules (/.../) of adblock: lists
  depends_on "pcre2"

  uses_from_macos "expat"

  # The test runs the daemon on a loopback port, so only build and
  # post-install are kept off the network.
  deny_network_access! [:build, :postinstall]

  # The adblock list and the DNSSEC root key are kept here; the daemon writes
  # both (it runs as root, see the service).
  def data_dir
    var/"unbound-doh"
  end

  def default_config
    <<~EOS
      # Default configuration of the unbound-doh formula: a caching resolver on
      # localhost that forwards every query over DNS-over-HTTPS (Cloudflare,
      # Google, Quad9) and blocks ads and trackers with the AdGuard DNS filter.
      # Edit freely: Homebrew keeps your copy on upgrade and puts its own new
      # default next to it as unbound.conf.default.
      # Reference: #{opt_pkgshare}/example.conf and `man #{opt_share}/man/man5/unbound.conf.5`.

      server:
        interface: 127.0.0.1
        interface: ::1
        port: 53
        access-control: 127.0.0.0/8 allow
        access-control: ::1/128 allow

        # The service starts as root to bind port 53, then drops to the user
        # who installed the formula (who owns #{var}/unbound-doh).
        username: "@@HOMEBREW-UNBOUND-USER@@"
        chroot: ""
        directory: "#{etc}/unbound"
        pidfile: "#{var}/run/unbound-doh.pid"
        # log to stderr, which the service writes to #{var}/log/unbound-doh.log
        use-syslog: no
        verbosity: 1

        # caching
        prefetch: yes
        serve-expired: yes
        serve-expired-ttl: 86400
        # After a network outage (sleep, a Wi-Fi change, a login page) every
        # DoH server is backed off; keep probing them so that names resolve
        # again soon after the network is back, instead of after up to
        # infra-host-ttl (15 minutes).
        infra-keep-probing: yes
        # Refresh the names in use shortly before they expire (off by default;
        # see cache-refresh in the unbound.conf man page):
        # cache-refresh: yes
        # cache-refresh-file: "#{data_dir}/cache-refresh.txt"

        # privacy and hardening
        qname-minimisation: yes
        hide-identity: yes
        hide-version: yes
        harden-glue: yes
        harden-dnssec-stripped: yes
        # DNS rebinding: public names may not answer private addresses
        private-address: 10.0.0.0/8
        private-address: 172.16.0.0/12
        private-address: 192.168.0.0/16
        private-address: 169.254.0.0/16
        private-address: fc00::/7
        private-address: fe80::/10
        # IPv4-mapped IPv6 (::ffff:192.168.1.1) would get around the lines above
        private-address: ::ffff:0:0/96

        # DNSSEC validation; the root key is set up at install and kept
        # current by Unbound (RFC 5011)
        auto-trust-anchor-file: "#{data_dir}/root.key"

        # certificates of the DNS-over-HTTPS servers are checked against the
        # CA store of OpenSSL
        tls-system-cert: yes

        # adblock: blocked names answer 0.0.0.0 / :: with this TTL, and an
        # Extended DNS Error "Blocked"
        adblock-ttl: 10
        adblock-log: no
        ede: yes

      # Ads and trackers: the AdGuard DNS filter, downloaded every 24 hours and
      # checked before use (a broken download keeps the previous list).
      # Let a blocked name through with:
      #   local-zone: "example.com." transparent
      # (in the server: section above), or at run time:
      #   #{opt_sbin}/unbound-control local_zone example.com transparent
      adblock:
        name: "adguard.adblock."
        url: "https://adguardteam.github.io/AdGuardSDNSFilter/Filters/filter.txt"
        zonefile: "#{data_dir}/adguard-dns-filter.txt"
        trust: partial

      # Every query is forwarded over DNS-over-HTTPS (RFC 8484), HTTP/2.
      forward-zone:
        name: "."
        forward-https-upstream: yes
        # Cloudflare
        forward-addr: 1.1.1.1#cloudflare-dns.com
        forward-addr: 1.0.0.1#cloudflare-dns.com
        forward-addr: 2606:4700:4700::1111#cloudflare-dns.com
        forward-addr: 2606:4700:4700::1001#cloudflare-dns.com
        # Google
        forward-addr: 8.8.8.8#dns.google
        forward-addr: 8.8.4.4#dns.google
        forward-addr: 2001:4860:4860::8888#dns.google
        forward-addr: 2001:4860:4860::8844#dns.google
        # Quad9 (malware blocking, DNSSEC)
        forward-addr: 9.9.9.9#dns.quad9.net
        forward-addr: 149.112.112.112#dns.quad9.net
        forward-addr: 2620:fe::fe#dns.quad9.net
        forward-addr: 2620:fe::9#dns.quad9.net

      # #{opt_sbin}/unbound-control status | reload | flush <name> | ...
      remote-control:
        control-enable: yes
        control-interface: "#{var}/run/unbound-doh.ctl"
        control-use-cert: no
    EOS
  end

  def install
    expat_prefix = if OS.mac?
      MacOS.sdk_for_formula(self).path/"usr"
    else
      formula_opt_prefix("expat")
    end
    args = %W[
      --prefix=#{prefix}
      --sysconfdir=#{etc}
      --enable-event-api
      --enable-tfo-client
      --enable-tfo-server
      --with-libevent=#{formula_opt_prefix("libevent")}
      --with-libexpat=#{expat_prefix}
      --with-libnghttp2=#{formula_opt_prefix("libnghttp2")}
      --with-libpcre2=#{formula_opt_prefix("pcre2")}
      --with-ssl=#{formula_opt_prefix("openssl@4")}
    ]
    system "./configure", *args

    # HTTP/2 to DoH upstreams needs nghttp2 >= 1.33; without it configure
    # silently falls back to HTTP/1.1, so fail the build instead.
    raise "configure did not enable HTTP/2 for DoH upstreams" unless File.read("config.h").include?(
      "#define USE_DOH_UPSTREAM_H2 1",
    )
    # Without PCRE2 the regex rules of adblock: lists are not used.
    raise "configure did not enable PCRE2 for adblock regex rules" unless File.read("config.h").include?(
      "#define HAVE_PCRE2 1",
    )

    system "make"
    # make install would put the example config in place when there is none;
    # keep it in pkgshare instead and install the default config below.
    system "make", "install", "configfile=#{buildpath}/example-not-installed.conf"
    pkgshare.install "doc/example.conf"

    (pkgshare/"unbound.conf.default").write default_config
    (buildpath/"unbound.conf").write default_config
    # An existing unbound.conf that differs is kept; Homebrew then installs
    # this one as unbound.conf.default next to it.
    (etc/"unbound").install buildpath/"unbound.conf"
  end

  post_install_steps do
    mkdir_p "unbound-doh", base: :var
    mkdir_p "run", base: :var
    mkdir_p "log", base: :var
    # The first root key for DNSSEC: the copy built into unbound-anchor (no
    # network here); Unbound keeps it current afterwards (RFC 5011).
    # unbound-anchor exits 1 when it wrote the key.
    unless_path_exists "unbound-doh/root.key", base: :var do
      run "unbound-anchor", args: ["-a", "{{var}}/unbound-doh/root.key"], base: :sbin, must_succeed: false,
          print_stderr: false, writable_paths: ["unbound-doh"], writable_base: :var
    end
    # The daemon drops to the installing user (see username: in the config).
    if_path_exists "{{etc}}/unbound/unbound.conf" do
      inreplace "unbound/unbound.conf", 'username: "@@HOMEBREW-UNBOUND-USER@@"', 'username: "{{user}}"',
                base: :etc, audit_result: false
    end
    if_path_exists "{{etc}}/unbound/unbound.conf.default" do
      inreplace "unbound/unbound.conf.default", 'username: "@@HOMEBREW-UNBOUND-USER@@"', 'username: "{{user}}"',
                base: :etc, audit_result: false
    end
  end

  def caveats
    <<~EOS
      The default configuration is #{etc}/unbound/unbound.conf:
        - listens on 127.0.0.1 and ::1, port 53
        - forwards over DNS-over-HTTPS to Cloudflare, Google and Quad9
        - blocks ads and trackers with the AdGuard DNS filter
        - validates DNSSEC
      If you already had an unbound.conf there, it was kept and the default
      is in #{etc}/unbound/unbound.conf.default.

      Start it (as root, for port 53):
        sudo brew services start #{name}

      Then use it as the system resolver, for example on macOS:
        networksetup -setdnsservers Wi-Fi 127.0.0.1 ::1
      and back to the DHCP servers:
        networksetup -setdnsservers Wi-Fi empty

      Let a blocked name through: add to the server: section
        local-zone: "example.com." transparent
      or at run time:
        #{opt_sbin}/unbound-control local_zone example.com transparent

      Control it (as root, or as the user who installed it):
        #{opt_sbin}/unbound-control status

      There is no fallback to plain DNS. On a network with a login page,
      switch the system DNS back (networksetup ... empty) to log in, or
      turn on cafe mode for a few minutes: names that are not cached go to
      the network's own DNS server, cached names are still answered:
        #{opt_sbin}/unbound-control captive 300 <the network's DNS server>
      and once logged in:
        #{opt_sbin}/unbound-control captive off
      The unbound formula from homebrew-core uses the same config file and
      port 53: do not run both services.

      Log: #{var}/log/unbound-doh.log
    EOS
  end

  service do
    run [opt_sbin/"unbound", "-d", "-c", etc/"unbound/unbound.conf"]
    keep_alive true
    require_root true
    log_path var/"log/unbound-doh.log"
    error_log_path var/"log/unbound-doh.log"
  end

  test do
    require "socket"

    # The default config is valid.
    conf = testpath/"default.conf"
    conf.write (pkgshare/"unbound.conf.default").read
      .gsub(/^\s*auto-trust-anchor-file:.*$/, "")
      .gsub("@@HOMEBREW-UNBOUND-USER@@", "")
    system sbin/"unbound-checkconf", conf

    # A blocked name is answered 0.0.0.0 by the daemon, without the network.
    port = free_port
    (testpath/"list.txt").write "||ads.blocked.adtest^\n"
    (testpath/"unbound.conf").write <<~EOS
      server:
        interface: 127.0.0.1@#{port}
        username: ""
        chroot: ""
        directory: "#{testpath}"
        pidfile: "#{testpath}/unbound.pid"
        use-syslog: no
        do-ip6: no
      adblock:
        name: "test.adblock."
        zonefile: "#{testpath}/list.txt"
    EOS
    system sbin/"unbound-checkconf", testpath/"unbound.conf"
    pid = spawn sbin/"unbound", "-d", "-c", testpath/"unbound.conf"
    begin
      qname = "ads.blocked.adtest".split(".").map { |l| [l.length].pack("C") + l }.join + "\0"
      query = [0x1234, 0x0100, 1, 0, 0, 0].pack("n6") + qname + [1, 1].pack("n2")
      answer = nil
      sock = UDPSocket.new
      20.times do
        sock.send query, 0, "127.0.0.1", port
        if sock.wait_readable(0.5)
          answer = sock.recvfrom(512).first
          break
        end
      end
      refute_nil answer, "no answer from unbound"
      assert_equal 1, answer[6, 2].unpack1("n"), "one answer record"
      assert_equal [0, 0, 0, 0], answer[-4, 4].unpack("C4"), "blocked name answers 0.0.0.0"
    ensure
      Process.kill("TERM", pid)
      Process.wait(pid)
    end
    assert_match version.to_s, shell_output("#{sbin}/unbound -V")
  end
end
