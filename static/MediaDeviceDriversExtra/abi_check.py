#!/usr/bin/env python3
"""Compares structure layouts recorded in the debug info of two sets of kernel modules.

    abi_check.py <directory of the running modules> <directory of the new modules>

A structure that both sets know must have the same size and member offsets, or the new modules would read and write the
wrong memory in the running ones. Exits 1 on any difference. Needs readelf.
"""
import glob
import os
import re
import subprocess
import sys

DIE = re.compile(r'^\s*<(\d+)><[0-9a-f]+>: Abbrev Number: \d+(?: \((DW_TAG_\w+)\))?')
ATTR = re.compile(r'^\s*<[0-9a-f]+>\s+(DW_AT_\w+)\s*:\s*(.*)$')


def value(text):
    # "(indirect string, offset: 0x1): name" -> "name"
    return re.sub(r'^\((?:indirect|indexed) string[^)]*\):\s*', '', text).strip()


def number(text):
    found = re.search(r'DW_OP_plus_uconst:\s*(\d+)', text)
    return int(found.group(1)) if found else int(text.split()[0], 0)


def structures(path, readelf):
    """{name: set of layouts}; a layout is (size, ((member, offset in bits, bit size), ...))"""
    result = {}
    stack = []  # open structures and unions: [depth, name, size, members]
    die = None  # (depth, tag, attributes)

    def finish():
        if die is None:
            return
        depth, tag, attrs = die
        while stack and stack[-1][0] >= depth:
            close()
        if tag in ('DW_TAG_structure_type', 'DW_TAG_union_type'):
            size = number(attrs['DW_AT_byte_size']) if 'DW_AT_byte_size' in attrs else None
            name = value(attrs['DW_AT_name']) if 'DW_AT_name' in attrs else None
            stack.append([depth, name if tag == 'DW_TAG_structure_type' else None, size, []])
        elif tag == 'DW_TAG_member' and stack and stack[-1][0] == depth - 1:
            offset = number(attrs.get('DW_AT_data_member_location', '0')) * 8
            bits = number(attrs['DW_AT_bit_size']) if 'DW_AT_bit_size' in attrs else 0
            # Compilers describe where a bit field is in two ways: both become its first bit (little-endian)
            if 'DW_AT_data_bit_offset' in attrs:
                offset = number(attrs['DW_AT_data_bit_offset'])
            elif 'DW_AT_bit_offset' in attrs:
                offset += number(attrs['DW_AT_byte_size']) * 8 - number(attrs['DW_AT_bit_offset']) - bits
            stack[-1][3].append((value(attrs.get('DW_AT_name', '')), offset, bits))

    def close():
        _, name, size, members = stack.pop()
        if name and size is not None:
            result.setdefault(name, set()).add((size, tuple(members)))

    process = subprocess.Popen([readelf, '--debug-dump=info', path], stdout=subprocess.PIPE,
                               stderr=subprocess.DEVNULL, universal_newlines=True, errors='replace')
    for line in process.stdout:
        start = DIE.match(line)
        if start:
            finish()
            die = (int(start.group(1)), start.group(2), {})
            continue
        attr = ATTR.match(line)
        if attr and die:
            die[2][attr.group(1)] = attr.group(2)
    finish()
    while stack:
        close()
    if process.wait() != 0:
        sys.exit('readelf failed on ' + path)
    return result


def collect(directory, readelf):
    merged = {}
    files = sorted(glob.glob(os.path.join(directory, '**', '*.ko'), recursive=True))
    if not files:
        sys.exit('no modules in ' + directory)
    for path in files:
        for name, layouts in structures(path, readelf).items():
            for layout in layouts:
                merged.setdefault(name, {}).setdefault(layout, os.path.basename(path))
    return merged


def main():
    readelf = os.environ.get('READELF', 'readelf')
    old, new = collect(sys.argv[1], readelf), collect(sys.argv[2], readelf)
    shared = sorted(set(old) & set(new))
    different = [name for name in shared if not set(new[name]) <= set(old[name])]
    # The app was built with newer DMA buffer headers than 4.14's; none of the Realtek drivers uses these
    ignored = [name for name in different if re.match(r'dma_(buf|fence)(_|$)', name)]
    bad = [name for name in different if name not in ignored]
    if ignored:
        print('ignored (DMA buffer structures): %s' % ', '.join(ignored))
    for name in bad:
        was = next(iter(old[name]))
        now = next(layout for layout in new[name] if layout not in old[name])
        print('DIFFERENT: struct %s: %d bytes in %s, %d bytes in %s'
              % (name, was[0], old[name][was], now[0], new[name][now]))
        print('    only running: %s' % sorted(set(was[1]) - set(now[1]))[:6])
        print('    only new:     %s' % sorted(set(now[1]) - set(was[1]))[:6])
    print('%d shared structures compared, %d different' % (len(shared), len(bad)))
    for name in ('dvb_adapter', 'dvb_frontend', 'device', 'i2c_client'):
        if name not in shared:
            sys.exit('struct %s was not compared: is debug info missing?' % name)
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
