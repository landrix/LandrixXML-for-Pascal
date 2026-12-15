<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:f="urn:f" exclude-result-prefixes="f">
<!-- function items made in an included module have its static base
     URI when the main module calls them -->
<xsl:include href="_base-inc.xsl"/>
<xsl:output method="text"/>
<xsl:template match="/" xml:base="http://main/">
<xsl:value-of select="ends-with(string(base-uri($f:plain('&lt;a/>'))), '/_base-inc.xsl'),
  base-uri($f:items[1]('&lt;a/>')), base-uri($f:items[2]('1')), base-uri($f:items[3]('x')),
  base-uri(f:mk()('1')), base-uri(parse-xml('&lt;a/>'))"/>
</xsl:template>
</xsl:stylesheet>
