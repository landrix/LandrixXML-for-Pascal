<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:f="urn:f" exclude-result-prefixes="f">
<!-- a stylesheet function has the static base URI of its own xml:base,
     not the one of the template that calls it -->
<xsl:output method="text"/>
<xsl:function name="f:doc" xml:base="http://fn/">
  <xsl:param name="s"/>
  <xsl:sequence select="base-uri(json-to-xml($s)), base-uri(parse-xml('&lt;a/>')),
    base-uri(parse-xml-fragment('x')), static-base-uri()"/>
</xsl:function>
<xsl:function name="f:item" xml:base="http://fi/">
  <xsl:sequence select="parse-xml#1"/>
</xsl:function>
<xsl:template match="/" xml:base="http://tpl/">
<xsl:value-of select="f:doc('1'), base-uri(f:item()('&lt;a/>')), base-uri(json-to-xml('1')), static-base-uri()"/>
</xsl:template>
</xsl:stylesheet>
