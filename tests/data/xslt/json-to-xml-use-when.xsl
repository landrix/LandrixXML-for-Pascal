<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xml:base="http://example.org/b/">
<!-- use-when knows json-to-xml, parse-xml and parse-xml-fragment; their
     documents have the static base URI of the attribute -->
<xsl:output method="text"/>
<xsl:template match="/">
<xsl:text use-when="base-uri(json-to-xml('1')) eq static-base-uri()">json-to-xml </xsl:text>
<xsl:text use-when="base-uri(parse-xml('&lt;a/>')) eq static-base-uri()">parse-xml </xsl:text>
<xsl:text use-when="base-uri(parse-xml-fragment('x')) eq static-base-uri()">parse-xml-fragment </xsl:text>
<xsl:text use-when="static-base-uri() eq 'http://example.org/b/'">base</xsl:text>
</xsl:template>
</xsl:stylesheet>
