<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- XPath 1.0 compatibility mode: an empty argument of parse-xml-fragment
     becomes the empty string; a literal () stays empty -->
<xsl:output method="text"/>
<xsl:template match="/">
<xsl:value-of select="count(parse-xml-fragment(/missing))"/>
<xsl:text> </xsl:text>
<xsl:value-of select="count(parse-xml-fragment(()))"/>
<xsl:text> </xsl:text>
<xsl:value-of select="count(parse-xml(()))"/>
<xsl:text> </xsl:text>
<xsl:value-of select="count(json-to-xml(()))"/>
</xsl:template>
</xsl:stylesheet>
