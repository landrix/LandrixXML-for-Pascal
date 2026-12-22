<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- a named initial mode: its use-accumulators count for the source document -->
<xsl:accumulator name="fig" as="xs:integer" initial-value="0">
  <xsl:accumulator-rule match="chap" select="0"/>
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:mode use-accumulators="fig"/>
<xsl:mode name="other" use-accumulators="a:all"/>
<xsl:template match="/" mode="#all">
  <out>
    <fig><xsl:try><xsl:value-of select="accumulator-after('fig')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></fig>
    <all><xsl:try><xsl:value-of select="accumulator-after('a:all')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></all>
  </out>
</xsl:template>
</xsl:stylesheet>
