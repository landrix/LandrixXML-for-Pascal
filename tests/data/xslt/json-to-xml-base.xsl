<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- the documents json-to-xml, parse-xml and parse-xml-fragment return
     have the static base URI of the call as their base URI (the module's,
     or the one xml:base gives; also through a function reference,
     function-lookup called as an item, a map and an inline function) -->
<xsl:output method="text"/>
<!-- items made under another xml:base, called in the template -->
<xsl:variable name="f" xml:base="http://x/" select="json-to-xml#1, function($s) { parse-xml($s) }"/>
<xsl:template match="/">
<xsl:value-of select="base-uri(json-to-xml('1')) eq static-base-uri(),
  base-uri(json-to-xml('[1]', map{})/*/*) eq static-base-uri(),
  base-uri(parse-xml('&lt;a/>')) eq static-base-uri(),
  base-uri(parse-xml-fragment('x')) eq static-base-uri(),
  empty(document-uri(json-to-xml('1'))),
  json-to-xml#1('2')/base-uri() eq static-base-uri()"/>
<xsl:text>|</xsl:text>
<r xml:base="http://example.org/a/"><xsl:value-of select="base-uri(json-to-xml('1')),
  base-uri(json-to-xml('{}', map{'liberal':true()})/*), base-uri(parse-xml('&lt;a/>')/*),
  base-uri(parse-xml-fragment('x')), json-to-xml#2('2', map{})/base-uri(),
  let $f := function-lookup#2 return
    base-uri($f(QName('http://www.w3.org/2005/xpath-functions', 'parse-xml'), 1)('&lt;a/>')),
  base-uri(map{'a': parse-xml#1}?a('&lt;a/>')), base-uri((function($s) { parse-xml($s) })('&lt;a/>'))"/></r>
<xsl:text>|</xsl:text>
<xsl:value-of select="$f[1]('1')/base-uri(), $f[2]('&lt;a/>')/base-uri()"/>
</xsl:template>
</xsl:stylesheet>
