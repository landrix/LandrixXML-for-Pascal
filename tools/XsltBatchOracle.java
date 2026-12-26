// LandrixXml - dependency-free XML library for Delphi and Free Pascal.
//
// Copyright (c) 2026 Landrix Software
// Licensed under the MIT License. See the LICENSE file in the project root
// or https://opensource.org/licenses/MIT for the full license text.
//
// Oracle of tools/rules-crosscheck.py: runs many transformations through
// Saxon's s9api in one Java process.
//
// Usage (source-file mode, the Saxon jar on the class path):
//   java -cp SAXON.jar tools/XsltBatchOracle.java JOBS THREADS
// JOBS: a UTF-8 file with one job per line, "XSL TAB SOURCE TAB OUT". A
// stylesheet is compiled once for the consecutive lines that name it; the
// stylesheets run on THREADS threads.
// Writes the serialized result to OUT, or "ERROR CODE" (the local name of
// the error code) to OUT.err after an error. Exit code 0 when every job
// left one of the two.

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import javax.xml.transform.stream.StreamSource;
import net.sf.saxon.s9api.Processor;
import net.sf.saxon.s9api.SaxonApiException;
import net.sf.saxon.s9api.Serializer;
import net.sf.saxon.s9api.XdmNode;
import net.sf.saxon.s9api.XmlProcessingError;
import net.sf.saxon.s9api.Xslt30Transformer;
import net.sf.saxon.s9api.XsltCompiler;
import net.sf.saxon.s9api.XsltExecutable;

public class XsltBatchOracle {

    // the code of e, or for a stylesheet that does not compile that of the
    // first error found
    static void error(String out, SaxonApiException e, List<XmlProcessingError> found) throws Exception {
        String code = e.getErrorCode() == null ? "none" : e.getErrorCode().getLocalName();
        for (XmlProcessingError f : found)
            if (!f.isWarning() && f.getErrorCode() != null) {
                code = f.getErrorCode().getLocalName();
                break;
            }
        Files.write(new File(out + ".err").toPath(), ("ERROR " + code + "\n").getBytes(StandardCharsets.UTF_8));
    }

    static void sheet(List<String[]> jobs) throws Exception {
        Processor p = new Processor(false);
        List<XmlProcessingError> found = new ArrayList<>();
        XsltExecutable x;
        try {
            XsltCompiler c = p.newXsltCompiler();
            c.setErrorList(found);
            x = c.compile(new StreamSource(new File(jobs.get(0)[0])));
        } catch (SaxonApiException e) {
            for (String[] job : jobs)
                error(job[2], e, found);
            return;
        }
        for (String[] job : jobs) {
            File out = new File(job[2]);
            try {
                // a base URI with the letters beyond ASCII as they are
                XdmNode doc = p.newDocumentBuilder().build(
                        new StreamSource(new File(job[1]).toURI().toString()));
                Xslt30Transformer t = x.load30();
                t.setGlobalContextItem(doc);
                t.setBaseOutputURI(out.toURI().toString());
                t.setMessageHandler(message -> { });
                Serializer s = t.newSerializer(out);
                t.applyTemplates(doc, s);
                s.close();
            } catch (SaxonApiException e) {
                out.delete();
                error(job[2], e, new ArrayList<>());
            }
        }
    }

    public static void main(String[] args) throws Exception {
        List<List<String[]>> sheets = new ArrayList<>();
        int count = 0;
        for (String line : Files.readAllLines(new File(args[0]).toPath(), StandardCharsets.UTF_8)) {
            if (line.isEmpty())
                continue;
            String[] job = line.split("\t");
            if (sheets.isEmpty() || !sheets.get(sheets.size() - 1).get(0)[0].equals(job[0]))
                sheets.add(new ArrayList<>());
            sheets.get(sheets.size() - 1).add(job);
            count++;
        }
        AtomicInteger failed = new AtomicInteger();
        ExecutorService pool = Executors.newFixedThreadPool(Integer.parseInt(args[1]));
        for (List<String[]> jobs : sheets)
            pool.execute(() -> {
                try {
                    sheet(jobs);
                } catch (Throwable e) {
                    failed.incrementAndGet();
                    System.err.println(jobs.get(0)[0] + ": " + e);
                }
            });
        pool.shutdown();
        pool.awaitTermination(1, TimeUnit.DAYS);
        System.out.println(sheets.size() + " stylesheets, " + count + " jobs, " + failed.get() + " failed");
        System.exit(failed.get() == 0 ? 0 : 1);
    }
}
