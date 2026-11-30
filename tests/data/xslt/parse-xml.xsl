<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- fn:parse-xml and fn:parse-xml-fragment on escaped markup in the
     source: copied, walked with templates and queried -->
<xsl:template match="/">
  <out>
    <xsl:variable name="d" select="parse-xml(doc/escaped)"/>
    <copy><xsl:copy-of select="$d"/></copy>
    <walk><xsl:apply-templates select="$d/order/item"/></walk>
    <sum><xsl:value-of select="sum($d//item/@qty)"/></sum>
    <frag><xsl:copy-of select="parse-xml-fragment(doc/fragment)"/></frag>
    <count><xsl:value-of select="count(parse-xml-fragment(doc/fragment)/node())"/></count>
  </out>
</xsl:template>
<xsl:template match="item"><i n="{@id}"><xsl:value-of select="."/></i></xsl:template>
</xsl:stylesheet>
