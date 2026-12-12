#!/usr/bin/env python3

"""
refcard reads the build/amforth.toc file in the current directory and produces a quick reference of words listed there.

It uses core/dev/categories to organize and sort the words. In the categories file, category definition starts with
category name and colon on the first line, followed by lines listing the words in order, offset from the start of the line by a tab.
Next category follows using the same format.

The .toc file consists of a single line for each word. The word line starts with the word type keyword (CODEWORD, COLON, ...), followed
by the word name in double quotes, followed by a symbolic label for the word, followed by optional comment that can include
the stack signature enclosed in parens, e.g. (n1 n2 -- n3), which can be followed by short description. The word line is terminated
by file/line reference separated from the rest of the line with character @.

The output of refcard is a series of tables, one for each category, listing the word name, stack signature and description
The output format can be simple columnar ascii, or html tables.
"""

import sys
import os
import re
import html
import textwrap
import argparse

def read_build_info():
    pattern = re.compile(r'.*>\s*\.ascii "(.*)"\s*$')
    bits = {}
    #for fn in ['words/env-cpu.s', 'words/env-board.s', 'words/build-info.s']:
    with open('build/amforth.lst-as', 'r') as f:
        key = None
        for line in f:
            if key:
                match = pattern.match(line)
                if match:
                    bits[key] = match.group(1)
                    key = None
                continue
            if line.endswith("PFA_ENV_CPU:\n"):
                key = 'cpu'
            elif line.endswith("PFA_ENV_BOARD:\n"):
                key = 'board'
            elif line.endswith("PFA_ENV_BUILD_TIME:\n"):
                key = 'time'
            elif line.endswith("PFA_ENV_BUILD_REV:\n"):
                key = 'rev'
    return f"{bits['cpu']} / {bits['board']} {bits['rev']} {bits['time']}"

def parse_legend_md(filepath):
    """
    Parses the legend.md file and extracts markdown tables.
    Returns a dictionary: { section_name: [(col1, col2), ...] }
    """
    legend = {}
    current_section = None
    current_table = []

    with open(filepath, 'r') as f:
        for line in f:
            line = line.rstrip()
            if not line:
                continue
            
            # Check for section heading
            if line.startswith('# '):
                # Save previous table if any
                if current_section and current_table:
                    legend[current_section] = current_table
                current_section = line[2:]  # Remove '# '
                current_table = []
                continue
            
            # Skip table header separators
            if line.startswith('---'):
                continue
            
            # Split table row into cells
            cols = [col.strip().replace("||", "|") for col in line.split(' | ')]
            # Remove empty strings from start/end (before first | and after last |)
            cols = [col for col in cols if col]
            if len(cols) >= 2:
                current_table.append(tuple(cols))
        
        # Save the last table
        if current_section and current_table:
            legend[current_section] = current_table
    
    return legend

def parse_categories(filepath):
    """
    Parses the categories file.
    Returns a list of (category_name, [word_list]) tuples.
    """
    categories = []
    current_category = None
    current_words = []

    with open(filepath, 'r') as f:
        for line in f:
            line = line.rstrip()
            if not line:
                continue
            
            # Category definition: Name followed by colon
            if not line[0].isspace() and line.endswith(':'):
                if current_category:
                    categories.append((current_category, current_words))
                current_category = line[:-1]
                current_words = []
            # Word definition: Indented
            elif line[0].isspace():
                words = line.split()
                current_words.extend(words)
        
        # Append the last category
        if current_category:
            categories.append((current_category, current_words))

    return categories

def parse_examples(filepath):
    """
    Parses a plain-text examples file mapping Forth words to example snippets.
    Format:
      ## comment lines (ignored)
      word [word2 ...]
          indented example line 1
          indented example line 2
    Returns a dictionary: { word_name: example_text }
    """
    examples = {}
    if not filepath or not os.path.isfile(filepath):
        return examples

    current_words = []
    current_lines = []

    def flush():
        if not current_words:
            return
        lines = list(current_lines)
        while lines and not lines[0].strip():
            lines.pop(0)
        while lines and not lines[-1].strip():
            lines.pop()
        if not lines:
            return
        body = textwrap.dedent('\n'.join(lines))
        for word in current_words:
            if word in examples:
                examples[word] += '\n\n' + body
            else:
                examples[word] = body

    with open(filepath, 'r') as f:
        for raw_line in f:
            line = raw_line.rstrip('\r\n')
            if line.startswith('##'):
                continue
            if not line.strip():
                if current_words:
                    current_lines.append('')
                continue
            if line[0].isspace():
                if current_words:
                    current_lines.append(line)
            else:
                flush()
                current_words = line.split()
                current_lines = []
        flush()

    return examples

def read_header_comment(location):
    """Return a multiline block comment immediately after a word header."""
    source, separator, line_number = location.rpartition(':')
    if not separator or not line_number.isdigit():
        return ''

    script_dir = os.path.dirname(os.path.abspath(__file__))
    candidates = [source] if os.path.isabs(source) else [
        source,
        os.path.join(script_dir, '..', source),
    ]
    source_path = next((path for path in candidates if os.path.isfile(path)), None)
    if source_path is None:
        return ''

    try:
        with open(source_path, 'r') as source_file:
            lines = source_file.readlines()
    except OSError:
        return ''

    next_line = int(line_number)
    if next_line >= len(lines):
        return ''
    following = lines[next_line]
    if not following.lstrip().startswith('/*'):
        return ''

    comment_match = re.match(r'^\s*/\*(.*?)\*/', following + ''.join(lines[next_line + 1:]), re.DOTALL)
    if not comment_match:
        return ''
    comment = comment_match.group(1)
    if '\n' not in comment and '\r' not in comment:
        return ''

    cleaned_lines = []
    for line in comment.splitlines():
        line = line.strip()
        if line.startswith('*'):
            line = line[1:].lstrip()
        cleaned_lines.append(line)
    return '\n'.join(cleaned_lines).strip()

def parse_toc(filepath, categories):
    """
    Parses the amforth.toc file.
    Returns a dictionary: { word_name: { 'signature': sig, 'description': desc } }
    Updates categories with an UNCATEGORIZED category containing
    words found in the TOC but not in the provided categories.
    """
    words_data = {}
    
    word_category_map = {}
    for category, words in categories:
        for word in words:
            word_category_map[word] = category
    uncategorized_set = set()
    mcu_words = set()
    
    if not os.path.exists(filepath):
        print(f"Error: TOC file not found at {filepath}", file=sys.stderr)
        return {}

    # Regex to capture: Type "Name" Label Comment @File
    # Example: CODEWORD "dup", DUP /* ( n -- n n ) Duplicate TOS */ @...
    pattern = re.compile(r'^(\w+)\s+"([^"]+)"\s*,\s*([^\s,]+)(\s*,\s*(\S+))?\s*((.*)\s+@\s+(\S+))?$')

    with open(filepath, 'r') as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            
            match = pattern.match(line)
            if match:
                word_type = match.group(1)
                name = match.group(2)
                # Replace double backslash with single backslash
                name = name.replace('\\\\', '\\')
                # Replace \xHH with ascii character for HH
                name = re.sub(r'\\x([0-9a-fA-F]{2})', lambda m: chr(int(m.group(1), 16)), name)
                # Replace \OOO with ascii character for OOO
                name = re.sub(r'\\([0-7]{3})', lambda m: chr(int(m.group(1), 8)), name)
                symbol = match.group(3)
                parameter = match.group(5)
                raw_comment = match.group(7).strip()
                location = match.group(8)
                location = os.path.normpath(location.replace('\\', '/'))
                
                if raw_comment.startswith("/*") and raw_comment.endswith("*/"):
                    raw_comment = raw_comment[2:-2].strip()
                elif raw_comment.startswith("@") or raw_comment.startswith("#"):
                    raw_comment = raw_comment[1:].strip()
                signature = ""
                description = raw_comment
                
                # Extract stack signature ( ... )
                sig_match = re.match(r'^((\s*\([^\)]*\))*)\s*(.*)$', raw_comment)
                if sig_match:
                    signature = sig_match.group(1)
                    description = sig_match.group(3)
                
                words_data[name] = {
                    'type': word_type,
                    'symbol': symbol,
                    'parameter': parameter if parameter else '',
                    'signature': signature,
                    'description': description,
                    'location': location,
                    'header_comment': read_header_comment(location),
                }
                
                
                if name not in word_category_map:
                    if 'mcu' in location.split('/'):
                        mcu_words.add(name)
                    else:
                        uncategorized_set.add(name)
    
    if mcu_words:
        categories.append(("MCU", sorted(mcu_words)))
    if uncategorized_set:
        categories.append(("UNCATEGORIZED", sorted(uncategorized_set)))
    
    return words_data

def is_selected_word_type(data, nowords):
    return data['type'].startswith('NO') == nowords

def get_refcard_groups(categories, words_db, nowords):
    if not nowords:
        return categories

    words_by_type = {}
    for word, data in words_db.items():
        if is_selected_word_type(data, nowords):
            words_by_type.setdefault(data['type'], []).append(word)
    return [(word_type, words_by_type[word_type]) for word_type in sorted(words_by_type)]

def generate_refcard(categories_file, toc_file, nowords=False):
    categories = parse_categories(categories_file)
    words_db = parse_toc(toc_file, categories)
    categories = get_refcard_groups(categories, words_db, nowords)
    build_info = read_build_info()
    title = "AmForth32 Reference Card (NOWORDS)" if nowords else "AmForth32 Reference Card"

    if not categories or not words_db:
        return

    # Column widths
    w_name = 20
    w_sig = 30
    
    # Header
    print(title)
    print(build_info)
    print()
    print(f"{'Word':<{w_name}} {'Stack Signature':<{w_sig}} Description")
    print("=" * 80)

    for cat_name, word_list in categories:
        print(f"\n{cat_name}")
        print("-" * len(cat_name))
        
        # Compute optimal column widths for this category
        w_name = 0
        w_sig = 0
        for word in word_list:
            data = words_db.get(word)
            if data:
                if not is_selected_word_type(data, nowords):
                    continue
                w_sig = max(w_sig, len(data['signature']))
            w_name = max(w_name, len(word))

        for word in word_list:
            data = words_db.get(word)
            if data:
                if not is_selected_word_type(data, nowords):
                    continue
                name = word
                sig = data['signature']
                desc = data['description']
                print(f"{name:<{w_name}} {sig:<{w_sig}} {desc}")
            else:
                # Word in category but not in TOC
                print(f"{word:<{w_name}} {'':<{w_sig}}")

def generate_html_refcard(categories_file, toc_file, nowords=False, examples_file=None):
    categories = parse_categories(categories_file)
    words_db = parse_toc(toc_file, categories)
    categories = get_refcard_groups(categories, words_db, nowords)
    build_info = read_build_info()
    title = "AmForth32 Reference Card (NOWORDS)" if nowords else "AmForth32 Reference Card"
    
    # Parse legend and examples
    script_dir = os.path.dirname(os.path.abspath(__file__))
    legend_file = os.path.join(script_dir, "../core/dev/legend.md")
    legend = parse_legend_md(legend_file)
    if examples_file is None:
        examples_file = os.path.join(script_dir, "../core/dev/examples")
    examples = parse_examples(examples_file)
    
    if not categories or not words_db:
        return

    css_path = os.path.join(script_dir, 'refcard.css')
    with open(css_path, 'r') as f:
        styles = f"<style>\n{f.read()}\n</style>"

    page_parts = []

    links = []
    for cat_name, _ in categories:
        anchor = html.escape(cat_name)
        links.append(f'<a href="#{anchor}">{anchor}</a>')
    links.append(f'<a href="#LEGEND">LEGEND</a>')
    page_parts.append("<p>" + " - ".join(links) + "</p>")

    for cat_name, word_list in categories:
        cat_esc = html.escape(cat_name)
        table = [
            f'<h2 id="{cat_esc}"><span>{cat_esc}</span><a class="back-top" href="#top">&uarr; top</a></h2>',
            "<table>",
        ]
        table.append("<tr><th>Word</th><th>Type</th><th>Stack Signature</th><th>Description</th><th>Location</th></tr>")
        
        for word in word_list:
            data = words_db.get(word)
            if data:
                if not is_selected_word_type(data, nowords):
                    continue
                name = html.escape(word)
                symbol = html.escape(data['symbol'])
                type = html.escape(data['type'])
                if data['signature']:
                    sig = html.escape(data['signature'])
                else:
                    sig = html.escape(data['parameter'])
                desc = html.escape(data['description'])
                loc = html.escape(data['location'])
                if data['header_comment']:
                    comment = html.escape(data['header_comment'])
                    desc_cell = (
                        f'<td class="tip-cell long-description" tabindex="0" aria-expanded="false">'
                        f'<span class="tip-inner">'
                        f'<span class="tip-label">{desc}</span>'
                        f'<span class="tip-badge" aria-hidden="true">i</span>'
                        f'</span>'
                        f'<span class="tip-tooltip" role="tooltip">'
                        f'<span class="tip-title"><span>Details</span></span>'
                        f'{comment}</span></td>'
                    )
                else:
                    desc_cell = f'<td>{desc}</td>'
                example_text = examples.get(word)
                if example_text:
                    ex_html = html.escape(example_text)
                    word_cell = (
                        f'<td class="tip-cell word-example" data-symbol="{symbol}" tabindex="0" aria-expanded="false">'
                        f'<span class="tip-inner">'
                        f'<span class="tip-label">{name}</span>'
                        f'<span class="tip-badge" aria-hidden="true">ex</span>'
                        f'</span>'
                        f'<span class="tip-tooltip" role="tooltip">'
                        f'<span class="tip-title"><span>Example</span><span class="word-symbol">{symbol}</span></span>'
                        f'{ex_html}</span></td>'
                    )
                else:
                    word_cell = f'<td title="{symbol}">{name}</td>'
                table.append(f'<tr>{word_cell}<td>{type}</td><td>{sig}</td>{desc_cell}<td class="location" data-copy-path="{loc}" tabindex="0" role="button" aria-label="Copy location {loc}" title="Click to copy">{loc}</td></tr>')
            else:
                name = html.escape(word)
                table.append(f"<tr><td>{name}</td></tr>")
        table.append("</table>")
        page_parts.append("\n".join(table))

    # Add Legend section from parsed legend data
    legend_parts = ['<h2 id="LEGEND"><span>LEGEND</span><a class="back-top" href="#top">&uarr; top</a></h2>']
    for section_name, table_rows in legend.items():
        legend_parts.append(f'<h3>{html.escape(section_name)}</h3>')
        legend_parts.append('<table>')
        legend_parts.append('<tr>' + ''.join(f'<th>{html.escape(h)}</th>' for h in table_rows[0]) + '</tr>')
        for row in table_rows[1:]:
            legend_parts.append('<tr>' + ''.join(f'<td>{html.escape(col)}</td>' for col in row) + '</tr>')
        legend_parts.append('</table>')
    page_parts.extend(legend_parts)

    template_path = os.path.join(script_dir, 'refcard.html')
    with open(template_path, 'r') as f:
        template = f.read()
    page = (template.replace("{{STYLES}}", styles)
                    .replace("{{TITLE}}", html.escape(title))
                    .replace("{{BUILD_INFO}}", html.escape(build_info))
                    .replace("{{CONTENT}}", "\n".join(page_parts)))
    print(page, end="")

if __name__ == "__main__":
    # Default paths based on description
    script_dir = os.path.dirname(os.path.abspath(__file__))
    default_categories = os.path.join(script_dir, "../core/dev/categories")
    default_examples = os.path.join(script_dir, "../core/dev/examples")
    
    parser = argparse.ArgumentParser(description="Generate AmForth reference card")
    parser.add_argument("toc_path", nargs='?', default="build/amforth.toc", help="Path to amforth.toc file")
    parser.add_argument("categories_path", nargs='?', default=default_categories, help="Path to categories file")
    parser.add_argument("--examples", default=default_examples, help="Path to examples file")
    parser.add_argument("--html", action="store_true", help="Output in HTML format")
    parser.add_argument("--nowords", action="store_true", help="Include only NO-WORD definitions")
    
    args = parser.parse_args()
    
    if args.html:
        generate_html_refcard(args.categories_path, args.toc_path, args.nowords, args.examples)
    else:
        generate_refcard(args.categories_path, args.toc_path, args.nowords)
