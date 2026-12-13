"""Read the Markdown that ships with Basis, including GitHub tables (macOS libcmark-gfm)."""
import ctypes as c
from ctypes.util import find_library
from functools import lru_cache
from xml.etree import ElementTree as ET

lib = c.CDLL(find_library('cmark-gfm'))
pointer = c.c_void_p
string = c.c_char_p


def bind(name, result, *args):
    function = getattr(lib, 'cmark_' + name)
    function.restype = result
    function.argtypes = args
    return function


bind('gfm_core_extensions_ensure_registered', None)()
new = bind('parser_new', pointer, c.c_int)
attach = bind('parser_attach_syntax_extension', c.c_int, pointer, pointer)
extension = bind('find_syntax_extension', pointer, string)
feed = bind('parser_feed', None, pointer, string, c.c_size_t)
finish = bind('parser_finish', pointer, pointer)
release = bind('parser_free', None, pointer)
xml = bind('render_xml', pointer, pointer, c.c_int)
drop = bind('node_free', None, pointer)
free = c.CDLL(None).free
free.argtypes = [pointer]
free.restype = None


@lru_cache(None)
def parse(path):
    source = path.read_bytes()
    source.decode('utf8')
    parser = new(0)
    for name in (b'table', b'autolink', b'strikethrough', b'tasklist'):
        feature = extension(name)
        if not feature or not attach(parser, feature):
            raise ValueError(f'unsupported Markdown extension {name}')
    feed(parser, source, len(source))
    node = finish(parser)
    release(parser)
    # CMARK_OPT_SOURCEPOS records the location of each parsed node.
    data = xml(node, 2)
    try:
        tree = ET.fromstring(c.string_at(data))
    finally:
        free(data)
        drop(node)
    for item in tree.iter():
        item.tag = item.tag.rsplit('}', 1)[-1]
    return tree
