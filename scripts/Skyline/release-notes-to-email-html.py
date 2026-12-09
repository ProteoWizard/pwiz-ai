"""Release notes markdown -> the MailChimp paste-in HTML of ai/docs/release-guide.md."""
import html, io, re, sys
src, dst = sys.argv[1], sys.argv[2]
S = '<span style="font-size: 13px">%s</span>'

def inline(text):
    """Escape, links, and split **bold** runs into their own strong spans."""
    out = []
    for i, part in enumerate(re.split(r'\*\*(.+?)\*\*', text)):
        if not part:
            continue
        esc = html.escape(part, quote=False)
        esc = re.sub(r'\[([^\]]+)\]\(([^)]+)\)', r'<a href="\2">\1</a>', esc)
        out.append(('<strong>' + S % esc + '</strong>') if i % 2 else S % esc)
    return ''.join(out)

blocks = []   # ('p', text) | ('li', text, [subitems])
for raw in io.open(src, encoding='utf-8').read().replace('\r\n', '\n').split('\n'):
    if not raw.strip():
        blocks.append(None)
        continue
    m = re.match(r'^(\s*)- (.*)$', raw)
    if m and m.group(1):
        blocks[-1][2].append(m.group(2))
    elif m:
        blocks.append(['li', m.group(2), []])
    elif blocks and blocks[-1] is not None:       # continuation of a wrapped line
        target = blocks[-1]
        if target[0] == 'li' and target[2]:
            target[2][-1] += ' ' + raw.strip()
        else:
            target[1] += ' ' + raw.strip()
    else:
        blocks.append(['p', raw.strip()])

lines, in_list, after_list = [], False, False
for b in blocks:
    if b is None:
        continue
    if b[0] == 'li':
        if not in_list:
            lines.append('<ul>')
            in_list = True
        lines.append('  <li>')
        lines.append('    <p>%s</p>' % inline(b[1]))
        if b[2]:
            lines.append('    <ul>')
            for sub in b[2]:
                lines += ['      <li>', '        <p>%s</p>' % inline(sub), '      </li>']
            lines.append('    </ul>')
        lines.append('  </li>')
        continue
    if in_list:
        lines.append('</ul>')
        in_list, after_list = False, True
    # MailChimp's text block has no paragraph spacing: an empty paragraph is the only gap
    if after_list or (lines and lines[-1].startswith('<p>')):
        lines.append('<p></p>')
    after_list = False
    lines.append('<p>%s</p>' % inline(b[1]))
io.open(dst, 'w', encoding='utf-8', newline='\n').write('\n'.join(lines) + '\n')
print(len(lines), 'lines')
