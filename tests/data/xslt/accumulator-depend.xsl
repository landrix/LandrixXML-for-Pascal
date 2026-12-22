<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- an accumulator whose rules read another one (before and after the descendants) -->
<xsl:accumulator name="count" initial-value="0">
  <xsl:accumulator-rule match="*" select="$value + 1"/>
</xsl:accumulator>
<xsl:accumulator name="sum" initial-value="0">
  <xsl:accumulator-rule match="*" select="$value + accumulator-before('count')"/>
  <xsl:accumulator-rule match="*" phase="end" select="$value + accumulator-after('count')"/>
</xsl:accumulator>
<xsl:mode use-accumulators="#all"/>
<xsl:template match="/">
  <out>
    <xsl:for-each select="//*">
      <n b="{accumulator-before('sum')}" a="{accumulator-after('sum')}"/>
    </xsl:for-each>
  </out>
</xsl:template>
</xsl:stylesheet>
