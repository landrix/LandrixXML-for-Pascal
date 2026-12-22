<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- two xsl:mode declarations of one precedence whose use-accumulators name the same
     accumulators do not conflict: another order, another prefix, an EQName, #all for all of them -->
<xsl:accumulator name="fig" as="xs:integer" initial-value="0">
  <xsl:accumulator-rule match="chap" select="0"/>
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:mode use-accumulators="a:all fig" xmlns:b="urn:acc"/>
<xsl:mode use-accumulators="fig b:all" xmlns:b="urn:acc"/>
<xsl:mode use-accumulators="Q{}fig Q{urn:acc}all"/>
<xsl:mode use-accumulators="#all"/>
<xsl:template match="/">
  <out fig="{accumulator-after('fig')}" all="{accumulator-after('a:all')}"/>
</xsl:template>
</xsl:stylesheet>
