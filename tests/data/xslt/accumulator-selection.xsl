<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- an initial match selection: the accumulators of the initial mode for its document -->
<xsl:accumulator name="fig" as="xs:integer" initial-value="0">
  <xsl:accumulator-rule match="chap" select="0"/>
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:mode use-accumulators="a:all"/>
<xsl:template match="chap">
  <out>
    <fig><xsl:try><xsl:value-of select="accumulator-after('fig')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></fig>
    <all><xsl:value-of select="accumulator-before('a:all'), accumulator-after('a:all')"/></all>
  </out>
</xsl:template>
</xsl:stylesheet>
