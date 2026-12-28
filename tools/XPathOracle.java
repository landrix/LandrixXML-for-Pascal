/*
 * LandrixXml - dependency-free XML library for Delphi and Free Pascal.
 *
 * Copyright (c) 2026 Landrix Software
 * Licensed under the MIT License. See the LICENSE file in the project root
 * or https://opensource.org/licenses/MIT for the full license text.
 *
 * Test oracle only, never part of the library: evaluates XPath expressions
 * with Saxon HE (the processor inside the KoSIT validator) and prints the
 * results in the format of the library's tests:
 *
 *   # EXPRESSION
 *   TYPE VALUE          one line per atomic item (xs:integer 3)
 *   node LOCATION       one line per node, location as SchXslt writes it
 *                       (a namespace node: namespace::PREFIX)
 *   map, array, function  one line per map, array or other function item
 *   map(*) FORM, array(*) FORM  with "nodes value": a map or array with
 *                       its content in the normal form of tools/xdmform.py
 *                       (map entries sorted by the UTF-8 bytes of the key form)
 *   error CODE          a static or dynamic error (XPTY0004, FORG0001, ...)
 *                       a code outside the W3C error namespace as Q{uri}local
 *   error internal      a Java exception inside Saxon, or it ran out of stack
 *                       or memory (exit code 1 at the end)
 *
 * Control characters and the backslash in values appear as \xHH.
 * The cases file has lines "ns PREFIX URI", "compat on" or "compat off"
 * (XPath 1.0 compatibility mode for the expressions that follow), "nodes
 * value" (nodes from then on as "node KIND Q{URI}LOCAL VALUE", KIND as
 * XPath names it, "-" for a node without a name, VALUE the string value,
 * spaces in the name as \x20: the format of tests/LandrixXmlQt3.dpr, for
 * tools/fuzz-xpath.py), "resource FILE" (the static base URI becomes the
 * folder of the cases file, so that unparsed-text(FILE) and json-doc(FILE)
 * read the file next to it; the library's test runner gives the bytes of
 * the file the URI FILE; set before the first expression wherever the
 * line stands) and "expr EXPRESSION"; the context item is the document
 * node.
 *
 *   javac -cp validator-1.6.3-standalone.jar -d OUT tools/XPathOracle.java
 *   java -cp OUT;validator-1.6.3-standalone.jar XPathOracle doc.xml cases.txt
 */

import java.io.File;
import java.io.FileDescriptor;
import java.io.FileOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import net.sf.saxon.s9api.DocumentBuilder;
import net.sf.saxon.s9api.Processor;
import net.sf.saxon.s9api.QName;
import net.sf.saxon.s9api.SaxonApiException;
import net.sf.saxon.s9api.XPathCompiler;
import net.sf.saxon.s9api.XPathSelector;
import net.sf.saxon.s9api.XdmArray;
import net.sf.saxon.s9api.XdmAtomicValue;
import net.sf.saxon.s9api.XdmFunctionItem;
import net.sf.saxon.s9api.XdmItem;
import net.sf.saxon.s9api.XdmMap;
import net.sf.saxon.s9api.XdmNode;
import net.sf.saxon.s9api.XdmNodeKind;
import net.sf.saxon.s9api.XdmValue;
import net.sf.saxon.s9api.Axis;
import net.sf.saxon.s9api.XdmSequenceIterator;

public class XPathOracle {
    public static void main(String[] args) throws Exception {
        PrintStream out = new PrintStream(new FileOutputStream(FileDescriptor.out), true, "UTF-8");
        Processor proc = new Processor(false);
        DocumentBuilder db = proc.newDocumentBuilder();
        XdmNode doc = db.build(new File(args[0]));
        XPathCompiler xc = proc.newXPathCompiler();
        // the Saxon profile: XPath 3.1, as Saxon 12 runs the expressions of XSLT 2.0
        // stylesheets (the KoSIT validator); set explicitly, not left to the default
        xc.setLanguageVersion("3.1");
        List<String> lines = Files.readAllLines(new File(args[1]).toPath(), StandardCharsets.UTF_8);
        boolean internal = false;
        boolean nodeValues = false;
        for (String line : lines) {
            if (line.startsWith("resource ")) {
                xc.setBaseURI(new File(args[1]).getAbsoluteFile().getParentFile().toURI());
            }
        }
        for (String line : lines) {
            if (line.startsWith("ns ")) {
                String[] p = line.substring(3).split(" ", 2);
                xc.declareNamespace(p[0], p[1]);
            } else if (line.equals("nodes value")) {
                nodeValues = true;
            } else if (line.startsWith("resource ")) {
                // set above
            } else if (line.startsWith("compat ")) {
                xc.setBackwardsCompatible(line.substring(7).trim().equals("on"));
            } else if (line.startsWith("expr ")) {
                String expr = line.substring(5);
                out.println("# " + expr);
                try {
                    XPathSelector sel = xc.compile(expr).load();
                    sel.setContextItem(doc);
                    XdmValue v = sel.evaluate();
                    for (XdmItem item : v) {
                        if (item instanceof XdmNode && nodeValues) {
                            out.println("node " + nodeValue((XdmNode) item));
                        } else if (item instanceof XdmNode) {
                            out.println("node " + esc(location((XdmNode) item)));
                        } else if (item instanceof XdmMap && nodeValues) {
                            out.println("map(*) " + esc(form(item)));
                        } else if (item instanceof XdmArray && nodeValues) {
                            out.println("array(*) " + esc(form(item)));
                        } else if (item instanceof XdmMap) {
                            out.println("map");
                        } else if (item instanceof XdmArray) {
                            out.println("array");
                        } else if (item instanceof XdmFunctionItem) {
                            out.println("function");
                        } else {
                            XdmAtomicValue a = (XdmAtomicValue) item;
                            out.println(typeName(a) + " " + esc(a.getStringValue()));
                        }
                    }
                } catch (SaxonApiException e) {
                    String code = e.getErrorCode() == null ? "unknown" : codeName(e.getErrorCode());
                    out.println("error " + code);
                } catch (RuntimeException | StackOverflowError | OutOfMemoryError e) {
                    // an unexpected item kind or a Saxon internal failure: keep
                    // going, but end with exit code 1 so no reference is written
                    out.println("error internal");
                    System.err.println("internal failure: " + expr + ": " + e);
                    internal = true;
                }
            }
        }
        if (internal) {
            System.err.println("internal failure in at least one expression");
            System.exit(1);
        }
    }

    // the error code: the local name in the W3C error namespace, the
    // EQName otherwise (ELandrixXmlXPathError.XPathCode)
    static String codeName(QName code) {
        String uri = code.getNamespaceURI();
        if (uri.equals("http://www.w3.org/2005/xqt-errors"))
            return code.getLocalName();
        return "Q{" + uri + "}" + code.getLocalName();
    }

    static String typeName(XdmAtomicValue a) {
        String t = a.getTypeName().getEQName();
        String xs = "Q{http://www.w3.org/2001/XMLSchema}";
        if (t.startsWith(xs)) {
            t = "xs:" + t.substring(xs.length());
        }
        return t;
    }

    static String esc(String s) {
        StringBuilder b = new StringBuilder();
        byte[] bytes = s.getBytes(StandardCharsets.UTF_8);
        String out = new String(bytes, StandardCharsets.UTF_8);
        for (int i = 0; i < out.length(); i++) {
            char c = out.charAt(i);
            if (c < 32 || c == '\\') {
                b.append(String.format("\\x%02X", (int) c));
            } else {
                b.append(c);
            }
        }
        return b.toString();
    }

    /* KIND NAME VALUE as tests/LandrixXmlQt3.dpr writes a node. */
    static String nodeValue(XdmNode n) {
        String kind = nodeKind(n);
        String name = "-";
        if (n.getNodeName() != null) {
            name = esc("Q{" + uri(n) + "}" + n.getNodeName().getLocalName()).replace(" ", "\\x20");
        }
        return kind + " " + name + " " + esc(n.getStringValue());
    }

    /* The normal form of an item inside a map or array (tools/xdmform.py). */
    static String form(XdmItem item) {
        if (item instanceof XdmMap) {
            // [key form, value form], sorted by the key form alone
            List<String[]> entries = new ArrayList<>();
            for (Map.Entry<XdmAtomicValue, XdmValue> e : ((XdmMap) item).entrySet()) {
                entries.add(new String[] {form(e.getKey()), sequenceForm(e.getValue())});
            }
            entries.sort((x, y) -> compareUtf8(x[0], y[0]));
            List<String> parts = new ArrayList<>();
            for (String[] e : entries) {
                parts.add(e[0] + ":" + e[1]);
            }
            return "map{" + String.join(", ", parts) + "}";
        }
        if (item instanceof XdmArray) {
            List<String> members = new ArrayList<>();
            for (XdmValue m : ((XdmArray) item).asList()) {
                members.add(sequenceForm(m));
            }
            return "array[" + String.join(", ", members) + "]";
        }
        if (item instanceof XdmNode) {
            XdmNode n = (XdmNode) item;
            String name = n.getNodeName() == null ? "-"
                    : quote("Q{" + uri(n) + "}" + n.getNodeName().getLocalName());
            return "node " + nodeKind(n) + " " + name + " " + quote(n.getStringValue());
        }
        if (item instanceof XdmFunctionItem) {
            XdmFunctionItem f = (XdmFunctionItem) item;
            // an anonymous function: no name (the name made up for it in
            // this namespace changes from run to run)
            boolean anonymous = f.getName() != null
                    && f.getName().getNamespaceUri().toString().equals(ANONYMOUS);
            String name = f.getName() == null || anonymous ? "-"
                    : quote("Q{" + f.getName().getNamespaceUri() + "}" + f.getName().getLocalName());
            return "function(*) " + name + " " + f.getArity();
        }
        XdmAtomicValue a = (XdmAtomicValue) item;
        String t = typeName(a);
        if (t.equals("xs:QName")) {
            net.sf.saxon.s9api.QName q = a.getQNameValue();
            return t + " " + quote("Q{" + q.getNamespaceUri() + "}" + q.getLocalName()) + " "
                    + quote(a.getStringValue());
        }
        return t + " " + quote(a.getStringValue());
    }

    static final String ANONYMOUS = "http://ns.saxonica.com/anonymous-type";

    static String sequenceForm(XdmValue v) {
        List<String> items = new ArrayList<>();
        for (XdmItem i : v) {
            items.add(form(i));
        }
        return "(" + String.join(", ", items) + ")";
    }

    static String quote(String s) {
        return "\"" + s.replace("\"", "\"\"") + "\"";
    }

    /* By the UTF-8 bytes (code points), not by UTF-16 units. */
    static int compareUtf8(String x, String y) {
        byte[] a = x.getBytes(StandardCharsets.UTF_8);
        byte[] b = y.getBytes(StandardCharsets.UTF_8);
        for (int i = 0; i < Math.min(a.length, b.length); i++) {
            if (a[i] != b[i]) {
                return (a[i] & 0xff) - (b[i] & 0xff);
            }
        }
        return a.length - b.length;
    }

    static String nodeKind(XdmNode n) {
        switch (n.getNodeKind()) {
            case DOCUMENT: return "document-node";
            case ELEMENT: return "element";
            case ATTRIBUTE: return "attribute";
            case TEXT: return "text";
            case COMMENT: return "comment";
            case PROCESSING_INSTRUCTION: return "processing-instruction";
            default: return "namespace";
        }
    }

    /* The location as SchXslt's schxslt:location writes it. */
    static String location(XdmNode n) {
        StringBuilder b = new StringBuilder();
        XdmNode cur = n;
        while (cur != null && cur.getNodeKind() != XdmNodeKind.DOCUMENT) {
            String seg;
            switch (cur.getNodeKind()) {
                case ATTRIBUTE:
                    seg = "@Q{" + uri(cur) + "}" + cur.getNodeName().getLocalName();
                    break;
                case ELEMENT:
                    seg = "Q{" + uri(cur) + "}" + cur.getNodeName().getLocalName() + "[" + position(cur) + "]";
                    break;
                case TEXT:
                    seg = "text()[" + position(cur) + "]";
                    break;
                case COMMENT:
                    seg = "comment()[" + position(cur) + "]";
                    break;
                case PROCESSING_INSTRUCTION:
                    seg = "processing-instruction(\"" + cur.getNodeName().getLocalName() + "\")[" + position(cur) + "]";
                    break;
                case NAMESPACE:
                    // the prefix, nothing after :: for the default namespace
                    seg = "namespace::" + (cur.getNodeName() == null ? "" : cur.getNodeName().getLocalName());
                    break;
                default:
                    seg = "";
            }
            b.insert(0, "/" + seg);
            cur = cur.getParent();
        }
        return b.length() == 0 ? "/" : b.toString();
    }

    static String uri(XdmNode n) {
        return n.getNodeName().getNamespaceUri().toString();
    }

    static int position(XdmNode n) {
        int p = 1;
        XdmSequenceIterator<XdmNode> it = n.axisIterator(Axis.PRECEDING_SIBLING);
        while (it.hasNext()) {
            XdmNode s = it.next();
            if (s.getNodeKind() == n.getNodeKind()
                    && (s.getNodeName() == null || s.getNodeName().equals(n.getNodeName()))) {
                p++;
            }
        }
        return p;
    }
}
