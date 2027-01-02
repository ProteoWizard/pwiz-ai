"""Common utilities for LabKey MCP server.

This module contains:
- Constants for default server configuration
- Shared helper functions (credentials, HTTP requests)
- LabKeySession class for authenticated POST requests with CSRF support
- WAF encoding/decoding for content fields
- WebDAV file operations (list, upload, download)
- Limited discovery (list_queries only - for proposing schema documentation)
"""

import json
import logging
import os
import base64
import http.cookiejar
import netrc
import ssl
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import quote, unquote, urlencode

import labkey
from labkey.query import ServerContext

logger = logging.getLogger("labkey_mcp")


# =============================================================================
# HTTPS Certificate Trust
# =============================================================================

def _create_https_context() -> ssl.SSLContext:
    """Build the SSL context every urllib request in this server verifies against.

    Python's default context on Windows trusts only the roots ALREADY in the Windows
    certificate store, and Windows downloads a root the first time one of its own
    clients needs it. On a new machine nothing has asked for the server's root yet,
    so urllib fails with CERTIFICATE_VERIFY_FAILED ("unable to get local issuer
    certificate") while the labkey SDK, which uses requests and its certifi bundle,
    works. Observed 2026-11-20 on a new laptop: the wiki read tools worked and
    update_wiki_page / list_wiki_attachments failed against skyline.ms.

    Adding the certifi bundle to the default context gives urllib the same roots the
    SDK has, and keeps the Windows store for any locally installed (corporate) root.
    """
    context = ssl.create_default_context()
    try:
        import certifi
        context.load_verify_locations(cafile=certifi.where())
    except Exception as e:  # certifi comes with requests and httpx, so this is unexpected
        logger.warning(f"certifi roots not loaded, using the system store only: {e}")
    return context


HTTPS_CONTEXT = _create_https_context()

# urllib.request.urlopen() goes through the installed opener, so this covers every
# urlopen call in the tools package without touching the call sites.
urllib.request.install_opener(
    urllib.request.build_opener(urllib.request.HTTPSHandler(context=HTTPS_CONTEXT))
)

# =============================================================================
# Default Server Configuration
# =============================================================================

# LABKEY_SERVER is a URL (e.g. "http://localhost:8080", "https://panoramaweb.org")
# or a bare hostname (e.g. "skyline.ms"); a bare hostname defaults to https.
# Devs point the MCP at a local LabKey via LABKEY_SERVER=http://localhost:8080.
DEFAULT_SERVER = os.environ.get("LABKEY_SERVER", "skyline.ms")


def _split_server(server: str) -> tuple[str, str]:
    """Parse a server arg into (scheme, host).

    Accepts a URL (``http://localhost:8080``, ``https://panoramaweb.org``) or
    a bare hostname (``skyline.ms``, ``localhost:8080``). A bare hostname
    defaults to https. The host portion preserves any ``:port`` and is fed
    unchanged to ServerContext / URL builders.
    """
    server = server.strip()
    if "://" in server:
        scheme, _, host = server.partition("://")
        return scheme.lower(), host.strip()
    return "https", server


def _server_url(server: str) -> str:
    """Return the ``scheme://host[:port]`` base URL for a server arg."""
    scheme, host = _split_server(server)
    return f"{scheme}://{host}"


DEFAULT_CONTAINER = "/home/issues/exceptions"

# Exception data schema (discovered from skyline.ms)
EXCEPTION_SCHEMA = "announcement"
EXCEPTION_QUERY = "Announcement"

# Testresults schema
TESTRESULTS_SCHEMA = "testresults"
DEFAULT_TEST_CONTAINER = "/home/development/Nightly x64"

# Wiki schema
WIKI_SCHEMA = "wiki"
DEFAULT_WIKI_CONTAINER = "/home/software/Skyline"

# Support board schema
ANNOUNCEMENT_SCHEMA_SUPPORT = "announcement"
DEFAULT_SUPPORT_CONTAINER = "/home/support"

# Issues schema
ISSUES_SCHEMA = "issues"
DEFAULT_ISSUES_CONTAINER = "/home/issues"


# =============================================================================
# Shared Helper Functions
# =============================================================================

def get_server_context(server: str, container_path: str) -> ServerContext:
    """Create a LabKey server context for API calls.

    Accepts ``server`` as a URL or bare hostname; the scheme determines
    ``use_ssl`` (bare hostnames default to https).

    Authentication is handled automatically via netrc file in standard locations:
    - ~/.netrc (Unix/Windows)
    - ~/_netrc (Windows)
    """
    scheme, host = _split_server(server)
    return ServerContext(
        host,
        container_path,
        use_ssl=(scheme == "https"),
    )


def get_netrc_credentials(server: str) -> tuple[str, str]:
    """Get credentials from netrc file.

    Args:
        server: Server URL or hostname (optionally with ``:port``). Any
            ``scheme://`` prefix and ``:port`` suffix are stripped before
            the netrc lookup, so a single ``machine localhost`` entry works
            for ``localhost``, ``localhost:8080``, and
            ``http://localhost:8080``.

    Returns:
        Tuple of (login, password)

    Raises:
        Exception: If no credentials found for server
    """
    home = Path.home()
    netrc_paths = [home / ".netrc", home / "_netrc"]
    _, host_with_port = _split_server(server)
    host = host_with_port.split(":", 1)[0]

    for netrc_path in netrc_paths:
        if netrc_path.exists():
            try:
                nrc = netrc.netrc(str(netrc_path))
                auth = nrc.authenticators(host)
                if auth:
                    login, _, password = auth
                    return login, password
            except Exception:
                continue

    raise Exception(f"No credentials found for {host} in netrc")


def make_authenticated_request(
    server: str,
    url: str,
    method: str = "GET",
    data: bytes = None,
    headers: dict = None,
    timeout: int = 30
) -> bytes:
    """Make an authenticated HTTP request to a LabKey server.

    Args:
        server: Server hostname for credential lookup
        url: Full URL to request
        method: HTTP method (GET, POST, etc.)
        data: Optional request body bytes
        headers: Optional additional headers
        timeout: Request timeout in seconds

    Returns:
        Response body as bytes
    """
    login, password = get_netrc_credentials(server)

    request = urllib.request.Request(url, data=data, method=method)
    credentials = base64.b64encode(f"{login}:{password}".encode()).decode()
    request.add_header("Authorization", f"Basic {credentials}")

    if headers:
        for key, value in headers.items():
            request.add_header(key, value)

    with urllib.request.urlopen(request, timeout=timeout) as response:
        return response.read()


def discovery_request(server: str, container_path: str, api_action: str, params: dict = None) -> dict:
    """Make a discovery API request using credentials from netrc.

    The labkey SDK doesn't expose getSchemas/getQueries/getContainers directly,
    so we use direct HTTP requests with authentication.

    Args:
        server: LabKey server hostname
        container_path: Container/folder path
        api_action: API action (e.g., 'query-getSchemas.api')
        params: Optional query parameters

    Returns:
        Parsed JSON response as dict
    """
    # Build URL with proper encoding for paths with spaces
    encoded_path = quote(container_path, safe="/")
    url = f"{_server_url(server)}{encoded_path}/{api_action}"
    if params:
        url = f"{url}?{urlencode(params)}"

    response_bytes = make_authenticated_request(server, url)
    return json.loads(response_bytes.decode())


def get_tmp_dir() -> Path:
    """Get the ai/.tmp directory for saving files.

    Creates the directory if it doesn't exist.

    Returns:
        Path to ai/.tmp directory
    """
    # Navigate from tools/ -> LabKeyMcp/ -> mcp/ -> ai/ -> .tmp/
    tmp_dir = Path(__file__).parent.parent.parent.parent / ".tmp"
    tmp_dir.mkdir(exist_ok=True)
    return tmp_dir


def get_daily_dir(date_str: str) -> Path:
    """Get the ai/.tmp/daily/YYYY-MM-DD directory for a specific date.

    Args:
        date_str: Date as YYYY-MM-DD or YYYYMMDD

    Returns:
        Path to ai/.tmp/daily/YYYY-MM-DD directory (created if needed)
    """
    if len(date_str) == 8 and "-" not in date_str:
        date_str = f"{date_str[:4]}-{date_str[4:6]}-{date_str[6:]}"
    daily_dir = get_tmp_dir() / "daily" / date_str
    daily_dir.mkdir(parents=True, exist_ok=True)
    return daily_dir


def get_daily_state_dir() -> Path:
    """Root for accumulated daily state that CANNOT be regenerated from LabKey.

    Defaults to ai/.tmp/daily, which is gitignored and local to one machine. Set
    PWIZ_DAILY_STATE_DIR to put it somewhere backed up instead - a network share
    whose snapshots IT can restore, e.g. M:\\home\\<user>\\daily. The per-date
    report folders stay local either way: those are regenerable, and the daily
    automation reads them back seconds after writing them.

    A configured directory that cannot be created is an ERROR, not a reason to
    fall back to the local default. Falling back silently would split the state
    across two locations, and the newer half would be the one nobody backs up.

    Returns:
        Path to the daily state root (created if needed)
    """
    configured = os.environ.get("PWIZ_DAILY_STATE_DIR")
    if configured:
        state_dir = Path(configured)
        try:
            state_dir.mkdir(parents=True, exist_ok=True)
        except OSError as e:
            raise RuntimeError(
                f"PWIZ_DAILY_STATE_DIR is set to {state_dir}, which cannot be created "
                f"or reached ({e}). Fix the path or unset the variable; refusing to "
                f"fall back to the local default and split the state in two."
            ) from e
        return state_dir
    return get_tmp_dir() / "daily"


def get_daily_history_dir() -> Path:
    """Get the daily/history directory for persistent state files.

    Contains accumulated state that cannot be regenerated from the LabKey
    database: exception-history.json (with filed issues, recorded fixes),
    nightly-history.json (with fix annotations), computer-status.json
    (with deactivation records and alarms).

    Location follows get_daily_state_dir().

    Returns:
        Path to the daily/history directory (created if needed)
    """
    history_dir = get_daily_state_dir() / "history"
    history_dir.mkdir(parents=True, exist_ok=True)
    return history_dir


def save_json_state(path: Path, data, keep: int = 10) -> Path:
    """Write one of the irreplaceable state files atomically, keeping prior copies.

    Two failure modes this exists to prevent, both observed on 2026-09-21:

    1. A truncating `open(path, 'w')` followed by a crash leaves the file empty or
       half-written, with no prior copy anywhere.
    2. A caller that rebuilds the file from a narrower query than the one that built
       it replaces a year of accumulated records with a week of them. That is a
       legitimate operation to want; it is not one to perform irreversibly.

    Writes to a temp file in the same directory and os.replace()s it into place, so
    a reader never sees a partial file. The previous contents rotate to
    <name>.<UTC timestamp>.json in a backups/ subdirectory, pruned to `keep`.

    Args:
        path: Destination file
        data: JSON-serializable object
        keep: How many rotated copies to retain (0 disables rotation)

    Returns:
        The path written
    """
    import shutil
    from datetime import datetime, timezone

    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)

    if keep > 0 and path.exists() and path.stat().st_size > 0:
        backups = path.parent / "backups"
        backups.mkdir(exist_ok=True)
        # Millisecond resolution plus a uniquifier: several writes can land in the
        # same second (record_test_fix is typically called once per affected test,
        # in a burst), and a colliding name would overwrite the copy just made -
        # silently reducing the rotation depth to one per second.
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%f")[:-3] + "Z"
        target = backups / f"{path.stem}.{stamp}{path.suffix}"
        dedupe = 0
        while target.exists():
            dedupe += 1
            target = backups / f"{path.stem}.{stamp}-{dedupe}{path.suffix}"
        try:
            shutil.copy2(path, target)
        except OSError as e:
            # A rotation that fails must not block the write, but must be audible.
            logger.warning(f"Could not rotate {path.name} before overwrite: {e}")
        else:
            existing = sorted(backups.glob(f"{path.stem}.*{path.suffix}"))
            for stale in existing[:-keep]:
                try:
                    stale.unlink()
                except OSError:
                    pass

    tmp_path = path.with_suffix(path.suffix + ".tmp")
    with open(tmp_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False, default=str)
    os.replace(tmp_path, path)
    return path


def get_daily_summaries_dir() -> Path:
    """Get the ai/.tmp/daily/summaries directory for daily summary JSONs.

    Contains daily-summary-YYYYMMDD.json files used by analyze_daily_patterns.
    These accumulate one file per day and are the trend history behind pattern
    analysis, so they follow get_daily_state_dir() alongside history/ rather than
    living with the regenerable per-date report folders.

    Returns:
        Path to the daily/summaries directory (created if needed)
    """
    summaries_dir = get_daily_state_dir() / "summaries"
    summaries_dir.mkdir(parents=True, exist_ok=True)
    return summaries_dir


# =============================================================================
# Authenticated Session with CSRF Support
# =============================================================================

class LabKeySession:
    """A simple session class for making authenticated LabKey requests with CSRF support.

    Following the pattern from ReportErrorDlg.cs:313-342.
    Uses urllib and http.cookiejar to maintain session cookies.
    """

    def __init__(self, server: str, login: str, password: str):
        self.server = server
        self.login = login
        self.password = password
        self.csrf_token = None

        # Set up cookie jar for session management
        self.cookie_jar = http.cookiejar.CookieJar()
        self.opener = urllib.request.build_opener(
            urllib.request.HTTPSHandler(context=HTTPS_CONTEXT),
            urllib.request.HTTPCookieProcessor(self.cookie_jar)
        )

        # Add basic auth header
        credentials = base64.b64encode(f"{login}:{password}".encode()).decode()
        self.auth_header = f"Basic {credentials}"

    def _establish_session(self):
        """GET to establish session and get CSRF token."""
        url = f"{_server_url(self.server)}/project/home/begin.view?"
        request = urllib.request.Request(url)
        request.add_header("Authorization", self.auth_header)

        with self.opener.open(request, timeout=30) as response:
            # Extract CSRF token from cookies
            for cookie in self.cookie_jar:
                if cookie.name == "X-LABKEY-CSRF":
                    self.csrf_token = cookie.value
                    break

        if not self.csrf_token:
            raise Exception("CSRF token not found in session cookies")

    def get(self, url: str, params: dict = None, headers: dict = None) -> dict:
        """Make a GET request with session cookies."""
        if params:
            url = f"{url}?{urlencode(params)}"

        request = urllib.request.Request(url)
        request.add_header("Authorization", self.auth_header)
        if self.csrf_token:
            request.add_header("X-LABKEY-CSRF", self.csrf_token)
        if headers:
            for key, value in headers.items():
                request.add_header(key, value)

        with self.opener.open(request, timeout=30) as response:
            return json.loads(response.read().decode())

    def get_html(self, url: str, headers: dict = None) -> str:
        """Make a GET request and return raw HTML response."""
        request = urllib.request.Request(url)
        request.add_header("Authorization", self.auth_header)
        if self.csrf_token:
            request.add_header("X-LABKEY-CSRF", self.csrf_token)
        if headers:
            for key, value in headers.items():
                request.add_header(key, value)

        with self.opener.open(request, timeout=30) as response:
            return response.read().decode("utf-8")

    def post_json(self, url: str, data: dict, headers: dict = None) -> tuple:
        """Make a POST request with JSON body. Returns (status_code, response_data)."""
        request = urllib.request.Request(url, method="POST")
        request.add_header("Authorization", self.auth_header)
        request.add_header("Content-Type", "application/json")
        if self.csrf_token:
            request.add_header("X-LABKEY-CSRF", self.csrf_token)
        if headers:
            for key, value in headers.items():
                request.add_header(key, value)

        json_data = json.dumps(data).encode("utf-8")
        request.data = json_data

        try:
            with self.opener.open(request, timeout=30) as response:
                return response.status, json.loads(response.read().decode())
        except urllib.error.HTTPError as e:
            # If the error body is itself JSON (LabKey's standard error response),
            # parse and return it so callers can read fields like `exception`
            # directly. Fall back to wrapping the raw body under `error` for
            # non-JSON responses.
            body = e.read().decode()
            try:
                parsed = json.loads(body)
                if isinstance(parsed, dict):
                    return e.code, parsed
            except (ValueError, json.JSONDecodeError):
                pass
            return e.code, {"error": body[:500]}

    def post_form(self, url: str, data: dict, headers: dict = None) -> tuple:
        """Make a POST request with form-encoded body. Returns (status_code, response_text)."""
        request = urllib.request.Request(url, method="POST")
        request.add_header("Authorization", self.auth_header)
        request.add_header("Content-Type", "application/x-www-form-urlencoded")
        if self.csrf_token:
            request.add_header("X-LABKEY-CSRF", self.csrf_token)
        if headers:
            for key, value in headers.items():
                request.add_header(key, value)

        form_data = urlencode(data).encode("utf-8")
        request.data = form_data

        try:
            with self.opener.open(request, timeout=30) as response:
                return response.status, response.read().decode("utf-8", errors="replace")
        except urllib.error.HTTPError as e:
            return e.code, e.read().decode("utf-8", errors="replace")[:500]

    def post_multipart(self, url: str, fields: dict, files: list, headers: dict = None, timeout: int = 300) -> tuple:
        """Make a multipart/form-data POST, as a browser form with file inputs does.

        Args:
            url: The action URL
            fields: Plain form fields (name -> string value)
            files: A list of (field_name, file_path) tuples; each is sent with its file name
                and a content type guessed from the extension

        Returns:
            (status_code, response_data): the JSON body parsed when it is JSON, else
            {"error": <text>} as post_json does
        """
        import mimetypes
        import uuid

        boundary = f"----LabKeyMcp{uuid.uuid4().hex}"
        body = bytearray()
        for name, value in fields.items():
            body += f"--{boundary}\r\nContent-Disposition: form-data; name=\"{name}\"\r\n\r\n{value}\r\n".encode("utf-8")
        for field_name, file_path in files:
            path = Path(file_path)
            content_type = mimetypes.guess_type(path.name)[0] or "application/octet-stream"
            body += (
                f"--{boundary}\r\nContent-Disposition: form-data; name=\"{field_name}\"; "
                f"filename=\"{path.name}\"\r\nContent-Type: {content_type}\r\n\r\n"
            ).encode("utf-8")
            body += path.read_bytes()
            body += b"\r\n"
        body += f"--{boundary}--\r\n".encode("utf-8")

        request = urllib.request.Request(url, data=bytes(body), method="POST")
        request.add_header("Authorization", self.auth_header)
        request.add_header("Content-Type", f"multipart/form-data; boundary={boundary}")
        if self.csrf_token:
            request.add_header("X-LABKEY-CSRF", self.csrf_token)
        if headers:
            for key, value in headers.items():
                request.add_header(key, value)

        try:
            with self.opener.open(request, timeout=timeout) as response:
                text = response.read().decode("utf-8", errors="replace")
                status = response.status
        except urllib.error.HTTPError as e:
            text = e.read().decode("utf-8", errors="replace")
            status = e.code
        try:
            parsed = json.loads(text)
            if isinstance(parsed, dict):
                return status, parsed
        except (ValueError, json.JSONDecodeError):
            pass
        return status, {"error": text[:500]}


def get_labkey_session(server: str) -> tuple:
    """Create an authenticated session with CSRF token for LabKey POST requests.

    Following the pattern from ReportErrorDlg.cs:313-342:
    1. GET to /project/home/begin.view? to establish session
    2. Extract X-LABKEY-CSRF cookie
    3. Return session with CSRF token for use in POST requests

    Args:
        server: LabKey server hostname

    Returns:
        Tuple of (LabKeySession, csrf_token)
    """
    login, password = get_netrc_credentials(server)

    # Create session and establish CSRF token
    session = LabKeySession(server, login, password)
    session._establish_session()

    return session, session.csrf_token


# =============================================================================
# WAF Encoding/Decoding
# =============================================================================

def encode_waf_body(content: str) -> str:
    """Encode content using LabKey's WAF (Web Application Firewall) format.

    The format is: /*{{base64/x-www-form-urlencoded/wafText}}*/[base64-encoded-url-encoded-content]

    Args:
        content: The raw content (HTML, Markdown, or text)

    Returns:
        WAF-encoded string ready for body fields
    """
    # Step 1: URL-encode the content (encodes special chars like <, >, &, etc.)
    url_encoded = quote(content, safe="")

    # Step 2: Base64 encode the URL-encoded content
    base64_encoded = base64.b64encode(url_encoded.encode("utf-8")).decode("ascii")

    # Step 3: Prepend the WAF hint comment
    return f"/*{{{{base64/x-www-form-urlencoded/wafText}}}}*/{base64_encoded}"


def decode_waf_body(waf_content: str) -> str:
    """Decode content from LabKey's WAF format.

    Args:
        waf_content: WAF-encoded string from a body field

    Returns:
        The decoded content
    """
    # Check for WAF prefix
    prefix = "/*{{base64/x-www-form-urlencoded/wafText}}*/"
    if waf_content.startswith(prefix):
        base64_content = waf_content[len(prefix):]
        url_encoded = base64.b64decode(base64_content).decode("utf-8")
        return unquote(url_encoded)

    # If not WAF encoded, return as-is
    return waf_content


# =============================================================================
# WebDAV File Operations
# =============================================================================

# WebDAV URL structure: https://{server}/_webdav{container_path}/@files/{subfolder}/{filename}
# Examples:
#   - Skyline-daily files: /_webdav/home/software/Skyline/daily/@files/
#   - Major release ZIP/MSI (ClickOnce era, to 26.1): /_webdav/home/software/Skyline/@files/installers/
#   - Inno Setup download folders (manifest + Setup programs, test/ subfolder):
#       Skyline-daily: /_webdav/home/software/Skyline/daily/installers/@files/
#       Skyline (27.1 on): /_webdav/home/software/Skyline/installers/@files/
#       Osprey: /_webdav/home/software/Osprey/installers/@files/


def build_webdav_url(server: str, container_path: str, subfolder: str = "", filename: str = "") -> str:
    """Build a WebDAV URL for a LabKey container's file repository.

    Args:
        server: LabKey server hostname
        container_path: Container path (e.g., "/home/software/Skyline/daily")
        subfolder: Optional subfolder within @files
        filename: Optional filename

    Returns:
        Full WebDAV URL
    """
    encoded_container = quote(container_path, safe="/")
    parts = [f"{_server_url(server)}/_webdav{encoded_container}/%40files"]
    if subfolder:
        parts.append(quote(subfolder, safe="/"))
    if filename:
        parts.append(quote(filename))
    return "/".join(parts)


def list_files_webdav(
    server: str,
    container_path: str,
    subfolder: str = "",
    timeout: int = 30,
) -> dict:
    """List files in a LabKey container's file repository via WebDAV PROPFIND.

    Args:
        server: LabKey server hostname
        container_path: Container path (e.g., "/home/software/Skyline/daily")
        subfolder: Optional subfolder within @files
        timeout: Request timeout in seconds

    Returns:
        Dict with 'success', 'files' (list of dicts with name, size, modified), and optionally 'error'
    """
    import xml.etree.ElementTree as ET

    url = build_webdav_url(server, container_path, subfolder)
    if not url.endswith("/"):
        url += "/"

    logger.info(f"Listing files at {url}")

    try:
        login, password = get_netrc_credentials(server)
        credentials = base64.b64encode(f"{login}:{password}".encode()).decode()

        # PROPFIND request with Depth: 1 to list immediate children
        request = urllib.request.Request(url, method="PROPFIND")
        request.add_header("Authorization", f"Basic {credentials}")
        request.add_header("Depth", "1")
        request.add_header("Content-Type", "application/xml")

        with urllib.request.urlopen(request, timeout=timeout) as response:
            xml_content = response.read().decode("utf-8")

        # Parse WebDAV XML response
        # Namespace handling for DAV:
        ns = {"d": "DAV:"}
        root = ET.fromstring(xml_content)

        files = []
        for response_elem in root.findall("d:response", ns):
            href = response_elem.find("d:href", ns)
            if href is None:
                continue

            href_text = href.text or ""
            # Skip the directory itself (first entry)
            if href_text.rstrip("/") == url.replace(_server_url(server), "").rstrip("/"):
                continue

            # Extract filename from href
            filename = href_text.rstrip("/").split("/")[-1]
            if not filename:
                continue

            # Get properties
            propstat = response_elem.find("d:propstat", ns)
            if propstat is None:
                continue

            prop = propstat.find("d:prop", ns)
            if prop is None:
                continue

            # Check if it's a collection (directory)
            resourcetype = prop.find("d:resourcetype", ns)
            is_dir = resourcetype is not None and resourcetype.find("d:collection", ns) is not None

            # Get size and modified date
            size_elem = prop.find("d:getcontentlength", ns)
            size = int(size_elem.text) if size_elem is not None and size_elem.text else 0

            modified_elem = prop.find("d:getlastmodified", ns)
            modified = modified_elem.text if modified_elem is not None else ""

            files.append({
                "name": filename,
                "size": size,
                "modified": modified,
                "is_directory": is_dir,
            })

        # Sort: directories first, then by name
        files.sort(key=lambda x: (not x["is_directory"], x["name"].lower()))

        return {
            "success": True,
            "url": url.replace("%40", "@"),
            "files": files,
        }

    except urllib.error.HTTPError as e:
        logger.error(f"List failed: HTTP {e.code} {e.reason}")
        return {"success": False, "error": f"HTTP {e.code}: {e.reason}"}
    except Exception as e:
        logger.error(f"List failed: {e}", exc_info=True)
        return {"success": False, "error": str(e)}


def download_file_webdav(
    server: str,
    container_path: str,
    filename: str,
    subfolder: str = "",
    local_path: str = None,
    timeout: int = 300,
) -> dict:
    """Download a file from a LabKey container's file repository via WebDAV.

    Args:
        server: LabKey server hostname
        container_path: Container path (e.g., "/home/software/Skyline/daily")
        filename: Name of file to download
        subfolder: Optional subfolder within @files
        local_path: Local path to save file (defaults to ai/.tmp/)
        timeout: Download timeout in seconds

    Returns:
        Dict with 'success', 'local_path', 'size', and optionally 'error'
    """
    url = build_webdav_url(server, container_path, subfolder, filename)

    logger.info(f"Downloading {url}")

    try:
        login, password = get_netrc_credentials(server)
        credentials = base64.b64encode(f"{login}:{password}".encode()).decode()

        request = urllib.request.Request(url, method="GET")
        request.add_header("Authorization", f"Basic {credentials}")

        with urllib.request.urlopen(request, timeout=timeout) as response:
            content = response.read()

        # Determine local path
        if local_path:
            save_path = Path(local_path)
        else:
            save_path = get_tmp_dir() / filename

        save_path.write_bytes(content)

        return {
            "success": True,
            "url": url.replace("%40", "@"),
            "local_path": str(save_path),
            "size": len(content),
        }

    except urllib.error.HTTPError as e:
        logger.error(f"Download failed: HTTP {e.code} {e.reason}")
        return {"success": False, "error": f"HTTP {e.code}: {e.reason}"}
    except Exception as e:
        logger.error(f"Download failed: {e}", exc_info=True)
        return {"success": False, "error": str(e)}


def upload_file_webdav(
    server: str,
    container_path: str,
    local_file_path: str,
    subfolder: str = "",
    remote_filename: str = None,
    timeout: int = 300,
) -> dict:
    """Upload a file to a LabKey container's file repository via WebDAV.

    Args:
        server: LabKey server hostname
        container_path: Container path (e.g., "/home/software/Skyline/daily")
        local_file_path: Path to local file to upload
        subfolder: Optional subfolder within @files (e.g., "installers")
        remote_filename: Optional remote filename (defaults to local filename)
        timeout: Upload timeout in seconds (default 300 for large files)

    Returns:
        Dict with 'success', 'url', 'size', and optionally 'error'
    """
    local_path = Path(local_file_path)
    if not local_path.exists():
        return {"success": False, "error": f"File not found: {local_file_path}"}

    filename = remote_filename or local_path.name
    file_size = local_path.stat().st_size

    url = build_webdav_url(server, container_path, subfolder, filename)

    logger.info(f"Uploading {local_path.name} ({file_size:,} bytes) to {url}")

    try:
        login, password = get_netrc_credentials(server)
        credentials = base64.b64encode(f"{login}:{password}".encode()).decode()

        # Read file content
        with open(local_path, "rb") as f:
            file_data = f.read()

        # Create PUT request
        request = urllib.request.Request(url, data=file_data, method="PUT")
        request.add_header("Authorization", f"Basic {credentials}")
        request.add_header("Content-Type", "application/octet-stream")
        request.add_header("Content-Length", str(file_size))

        with urllib.request.urlopen(request, timeout=timeout) as response:
            status = response.status
            logger.info(f"Upload complete: HTTP {status}")

        return {
            "success": True,
            "url": url.replace("%40", "@"),  # Return human-readable URL
            "size": file_size,
            "status": status,
        }

    except urllib.error.HTTPError as e:
        error_body = ""
        try:
            error_body = e.read().decode("utf-8", errors="replace")[:500]
        except Exception:
            pass
        logger.error(f"Upload failed: HTTP {e.code} {e.reason}: {error_body}")
        return {
            "success": False,
            "url": url.replace("%40", "@"),
            "error": f"HTTP {e.code}: {e.reason}",
            "details": error_body,
        }
    except Exception as e:
        logger.error(f"Upload failed: {e}", exc_info=True)
        return {"success": False, "error": str(e)}


# =============================================================================
# Limited Discovery Tools
# =============================================================================

def register_tools(mcp):
    """Register limited discovery tools.

    Only list_queries is exposed - enough to see what tables exist,
    but not enough to poke around with raw queries. When Claude needs
    data from a table, it should propose schema documentation work
    rather than trying to query directly.
    """

    @mcp.tool()
    async def current_target() -> str:
        """[?] Report the LabKey server this MCP is configured to hit (verifies dev vs prod)."""
        return _server_url(DEFAULT_SERVER)

    @mcp.tool()
    async def list_queries(
        schema_name: str,
        server: str = DEFAULT_SERVER,
        container_path: str = DEFAULT_CONTAINER,
    ) -> str:
        """[?] See available tables/queries. → development-guide.md"""
        try:
            result = discovery_request(
                server,
                container_path,
                "query-getQueries.api",
                {"schemaName": schema_name}
            )

            if result and "queries" in result:
                queries = result["queries"]
                lines = [
                    f"Queries/tables in '{schema_name}' at {container_path}:",
                    "",
                ]
                for q in sorted(queries, key=lambda x: x.get("name", "")):
                    name = q.get("name", "unknown")
                    title = q.get("title", "")
                    if title and title != name:
                        lines.append(f"  - {name} ({title})")
                    else:
                        lines.append(f"  - {name}")

                lines.extend([
                    "",
                    "To access a table, propose schema documentation:",
                    "  1. Create stub: LabKeyMcp/queries/{schema}/{table}-schema.md",
                    "  2. Human populates from LabKey Schema Browser",
                    "  3. Design server-side query as .sql file",
                    "  4. Add high-level MCP tool",
                ])
                return "\n".join(lines)
            return f"No queries found in schema '{schema_name}'."

        except Exception as e:
            logger.error(f"Error listing queries: {e}", exc_info=True)
            return f"Error listing queries: {e}"

    @mcp.tool()
    async def fetch_labkey_page(
        view_name: str,
        server: str = DEFAULT_SERVER,
        container_path: str = DEFAULT_TEST_CONTAINER,
        params: dict = None,
    ) -> str:
        """[E] Fetch authenticated LabKey page (HTML). → development-guide.md"""
        try:
            # Build URL with proper encoding for paths with spaces
            encoded_path = quote(container_path, safe="/")
            url = f"{_server_url(server)}{encoded_path}/{view_name}"
            if params:
                url = f"{url}?{urlencode(params)}"

            logger.info(f"Fetching page: {url}")
            response_bytes = make_authenticated_request(server, url, timeout=60)
            html_content = response_bytes.decode('utf-8', errors='replace')

            # Save to file to avoid overwhelming context
            # Generate filename from view_name, params, and date
            from datetime import datetime
            import re
            date_stamp = datetime.now().strftime("%Y%m%d")
            safe_view = view_name.replace('.view', '').replace('-', '_')
            folder = container_path.split('/')[-1].replace(' ', '_')
            if params:
                # Sanitize param values to be filesystem-safe
                param_str = '_'.join(f"{k}{re.sub(r'[^a-zA-Z0-9]', '', str(v))}" for k, v in params.items())
                filename = f"page-{safe_view}-{param_str}-{date_stamp}.html"
            else:
                filename = f"page-{safe_view}-{folder}-{date_stamp}.html"

            filepath = get_tmp_dir() / filename
            filepath.write_text(html_content, encoding='utf-8')

            # Return summary and filepath
            lines = [
                f"Saved {len(html_content):,} chars to: {filepath}",
                f"URL: {url}",
                "",
                "Use Read tool to examine the file content.",
            ]
            return "\n".join(lines)

        except urllib.error.HTTPError as e:
            return f"HTTP Error {e.code}: {e.reason}"
        except Exception as e:
            logger.error(f"Error fetching page: {e}", exc_info=True)
            return f"Error fetching page: {e}"

    @mcp.tool()
    async def list_files(
        container_path: str,
        subfolder: str = "",
        server: str = DEFAULT_SERVER,
    ) -> str:
        """[D] List files in container via WebDAV. → files.md"""
        try:
            result = list_files_webdav(
                server=server,
                container_path=container_path,
                subfolder=subfolder,
            )

            if result["success"]:
                files = result["files"]
                if not files:
                    return f"No files found at {result['url']}"

                lines = [f"Files at {result['url']}:", ""]
                for f in files:
                    if f["is_directory"]:
                        lines.append(f"  [DIR] {f['name']}/")
                    else:
                        size_mb = f["size"] / (1024 * 1024)
                        lines.append(f"  {f['name']} ({size_mb:.1f} MB)")
                return "\n".join(lines)
            else:
                return f"List failed: {result.get('error', 'Unknown error')}"

        except Exception as e:
            logger.error(f"Error listing files: {e}", exc_info=True)
            return f"Error listing files: {e}"

    @mcp.tool()
    async def download_file(
        filename: str,
        container_path: str,
        subfolder: str = "",
        local_path: str = None,
        server: str = DEFAULT_SERVER,
    ) -> str:
        """[D] Download file from container via WebDAV. Saves to ai/.tmp/. → files.md"""
        try:
            result = download_file_webdav(
                server=server,
                container_path=container_path,
                filename=filename,
                subfolder=subfolder,
                local_path=local_path,
            )

            if result["success"]:
                size_mb = result["size"] / (1024 * 1024)
                return f"Downloaded {result['url']} ({size_mb:.1f} MB) to {result['local_path']}"
            else:
                return f"Download failed: {result.get('error', 'Unknown error')}"

        except Exception as e:
            logger.error(f"Error downloading file: {e}", exc_info=True)
            return f"Error downloading file: {e}"

    @mcp.tool()
    async def upload_file(
        local_file_path: str,
        container_path: str,
        subfolder: str = "",
        remote_filename: str = None,
        server: str = DEFAULT_SERVER,
    ) -> str:
        """[D] Upload file to container via WebDAV. → files.md"""
        try:
            result = upload_file_webdav(
                server=server,
                container_path=container_path,
                local_file_path=local_file_path,
                subfolder=subfolder,
                remote_filename=remote_filename,
            )

            if result["success"]:
                size_mb = result["size"] / (1024 * 1024)
                return f"Uploaded successfully: {result['url']} ({size_mb:.1f} MB)"
            else:
                error_msg = f"Upload failed: {result.get('error', 'Unknown error')}"
                if "details" in result:
                    error_msg += f"\nDetails: {result['details']}"
                return error_msg

        except Exception as e:
            logger.error(f"Error uploading file: {e}", exc_info=True)
            return f"Error uploading file: {e}"
