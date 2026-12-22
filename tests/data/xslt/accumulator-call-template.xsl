<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- an accumulator rule whose sequence constructor calls a named template
     and uses an attribute set -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:attribute-set name="set"><xsl:attribute name="a">1</xsl:attribute></xsl:attribute-set>
<xsl:accumulator name="trace" initial-value="''" as="xs:string">
  <xsl:accumulator-rule match="e">
    <xsl:variable name="step"><xsl:call-template name="step"/></xsl:variable>
    <xsl:variable name="element"><x xsl:use-attribute-sets="set"/></xsl:variable>
    <xsl:sequence select="concat($value, $step, $element/x/@a)"/>
  </xsl:accumulator-rule>
</xsl:accumulator>
<xsl:template name="step"><xsl:value-of select="concat('[', @t, ']')"/></xsl:template>
<xsl:template match="/">
<out>
<xsl:for-each select="doc('_merge-a.xml')/log/e">
  <e v="{accumulator-before('trace')}"/>
</xsl:for-each>
</out>
</xsl:template>
</xsl:stylesheet>
