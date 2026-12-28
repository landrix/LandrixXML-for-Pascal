// LandrixXml - dependency-free XML library for Delphi and Free Pascal.
//
// Copyright (c) 2026 Landrix Software
// Licensed under the MIT License. See the LICENSE file in the project root
// or https://opensource.org/licenses/MIT for the full license text.
//
// Oracle of tools/gen-xslt-testdata.py for the cases with a NAME.invoke
// file: runs a stylesheet through Saxon's s9api with an initial function
// and its arguments, initial template or mode parameters (tunnel ones
// too) or an initial match selection.
//
// Usage (source-file mode, the Saxon jar on the class path):
//   java -cp SAXON.jar tools/XsltInvokeOracle.java XSL SOURCE OUT PARAMS INVOKE
// SOURCE: the source document ("-" none), OUT: the output file, PARAMS:
// NAME.params ("-" none; NAME=VALUE, ?NAME=EXPR, "static " in front of a
// static one), INVOKE: NAME.invoke, one directive per line:
//   function NAME      the initial function (EQName Q{uri}local or a name
//                      without a namespace)
//   arg EXPR           its next argument, the value of an XPath expression
//   template NAME      the initial template
//   mode NAME          the initial mode
//   param NAME EXPR    an initial template or mode parameter
//   tunnel NAME EXPR   a tunnel one
//   select EXPR        the initial match selection (the source document
//                      node as the context item, the URI of the
//                      stylesheet as the static base URI)
//   nosource           run without the source document (no global
//                      context item)
// Writes the output to OUT and exits with 0, or prints "ERROR CODE" (the
// local name of a W3C error code, the EQName Q{uri}local of any other) to
// the error output and exits with 2.

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import javax.xml.transform.stream.StreamSource;
import net.sf.saxon.s9api.Destination;
import net.sf.saxon.s9api.Processor;
import net.sf.saxon.s9api.QName;
import net.sf.saxon.s9api.SaxonApiException;
import net.sf.saxon.s9api.XPathCompiler;
import net.sf.saxon.s9api.XPathSelector;
import net.sf.saxon.s9api.XdmItem;
import net.sf.saxon.s9api.XdmNode;
import net.sf.saxon.s9api.XdmValue;
import net.sf.saxon.s9api.Xslt30Transformer;
import net.sf.saxon.s9api.XsltCompiler;
import net.sf.saxon.s9api.XsltExecutable;

public class XsltInvokeOracle {

    static QName name(String s) {
        s = s.trim();
        if (s.startsWith("Q{")) {
            int i = s.indexOf('}');
            return new QName(s.substring(2, i), s.substring(i + 1));
        }
        return new QName("", s);
    }

    static XdmValue eval(Processor p, String expr, XdmItem context) throws SaxonApiException {
        return eval(p, expr, context, null);
    }

    static XdmValue eval(Processor p, String expr, XdmItem context, java.net.URI base) throws SaxonApiException {
        XPathCompiler c = p.newXPathCompiler();
        if (base != null)
            c.setBaseURI(base);
        XPathSelector s = c.compile(expr).load();
        if (context != null)
            s.setContextItem(context);
        return s.evaluate();
    }

    static List<String> lines(String file) throws Exception {
        List<String> result = new ArrayList<>();
        if (file.equals("-"))
            return result;
        for (String line : Files.readAllLines(new File(file).toPath(), StandardCharsets.UTF_8))
            if (!line.trim().isEmpty())
                result.add(line);
        return result;
    }

    // the error code: the local name in the W3C error namespace, the
    // EQName otherwise (ELandrixXmlXPathError.XPathCode)
    static String codeName(QName code) {
        String uri = code.getNamespaceURI();
        if (uri.equals("http://www.w3.org/2005/xqt-errors"))
            return code.getLocalName();
        return "Q{" + uri + "}" + code.getLocalName();
    }

    public static void main(String[] args) throws Exception {
        Processor p = new Processor(false);
        try {
            run(p, args);
        } catch (SaxonApiException e) {
            String code = e.getErrorCode() == null ? "FOER0000" : codeName(e.getErrorCode());
            System.err.println("ERROR " + code + " " + e.getMessage());
            System.exit(2);
        }
    }

    static void run(Processor p, String[] args) throws Exception {
        String xsl = args[0], source = args[1], out = args[2];
        List<String> params = lines(args[3]);
        List<String> invoke = lines(args[4]);
        XsltCompiler c = p.newXsltCompiler();
        Map<QName, XdmValue> globals = new HashMap<>();
        for (String line : params) {
            boolean isStatic = line.startsWith("static ");
            if (isStatic)
                line = line.substring(7);
            int eq = line.indexOf('=');
            String key = line.substring(0, eq);
            XdmValue v;
            if (key.startsWith("?")) {
                key = key.substring(1);
                v = eval(p, line.substring(eq + 1), null);
            } else
                v = new net.sf.saxon.s9api.XdmAtomicValue(line.substring(eq + 1),
                        net.sf.saxon.s9api.ItemType.UNTYPED_ATOMIC);
            // as the command line: every parameter static too
            c.setParameter(name(key), v);
            globals.put(name(key), v);
        }
        XsltExecutable e = c.compile(new StreamSource(new File(xsl)));
        Xslt30Transformer t = e.load30();
        t.setStylesheetParameters(globals);
        File outFile = new File(out);
        t.setBaseOutputURI(outFile.toURI().toString());
        String function = null, template = null, mode = null, select = null;
        boolean noSource = false;
        List<XdmValue> fnArgs = new ArrayList<>();
        Map<QName, XdmValue> tparams = new HashMap<>(), tunnels = new HashMap<>();
        XdmNode doc = null;
        if (!source.equals("-"))
            doc = p.newDocumentBuilder().build(new File(source));
        for (String line : invoke) {
            String[] w = line.trim().split(" ", 2);
            switch (w[0]) {
                case "function": function = w[1]; break;
                case "arg": fnArgs.add(eval(p, w[1], null)); break;
                case "template": template = w[1]; break;
                case "mode": mode = w[1]; break;
                case "select": select = w[1]; break;
                case "nosource": noSource = true; break;
                case "param":
                case "tunnel": {
                    String[] nv = w[1].split(" ", 2);
                    (w[0].equals("param") ? tparams : tunnels).put(name(nv[0]), eval(p, nv[1], null));
                    break;
                }
                default: throw new IllegalArgumentException("unknown directive " + w[0]);
            }
        }
        if (noSource)
            doc = null;
        if (doc != null)
            t.setGlobalContextItem(doc);
        t.setInitialTemplateParameters(tparams, false);
        t.setInitialTemplateParameters(tunnels, true);
        Destination dest = t.newSerializer(outFile);
        if (function != null)
            t.callFunction(name(function), fnArgs.toArray(new XdmValue[0]), dest);
        else if (template != null) {
            if (mode != null)
                t.setInitialMode(name(mode));
            t.callTemplate(name(template), dest);
        } else {
            if (mode != null)
                t.setInitialMode(name(mode));
            XdmValue selection = select != null ? eval(p, select, doc, new File(xsl).toURI()) : doc;
            t.applyTemplates(selection, dest);
        }
        dest.close();
    }
}
