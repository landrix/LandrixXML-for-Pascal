<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  exclude-result-prefixes="xs f map array">
<!-- XSLT 3.0 xsl:copy with select: the item to copy is the focus of the body; none gives nothing; an atomic value, a map or a function item is itself, an array its members -->
<xsl:function name="f:c"><xsl:param name="n"/><xsl:copy select="$n"><xsl:attribute name="a" select="1"/></xsl:copy></xsl:function>
<xsl:template match="/">
<out><a><xsl:copy select="5"/>|<xsl:copy select="()">no</xsl:copy>|<xsl:copy select="[1, 2]"/></a>
<b><xsl:copy select="/doc/x"><xsl:attribute name="p" select="position(), last(), name()"/><y/></xsl:copy></b>
<c><xsl:copy select="/"><z/></xsl:copy></c>
<d><xsl:for-each select="/doc/x"><xsl:copy select="..">t<xsl:value-of select="name()"/></xsl:copy></xsl:for-each></d>
<e><xsl:variable name="v" as="item()*"><xsl:copy select="map{1: 2}"/><xsl:copy select="abs#1"/></xsl:variable><xsl:value-of select="$v[1](1), $v[2](-3)"/></e>
<f><xsl:sequence select="f:c(/doc/x)"/></f>
</out>
</xsl:template>
</xsl:stylesheet>
