<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- xsl:mode use-accumulators: the accumulators applicable to the source document are those
     of the initial mode (the unnamed one here), also in a template of another mode -->
<xsl:accumulator name="fig" as="xs:integer" initial-value="0">
  <xsl:accumulator-rule match="chap" select="0"/>
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:mode use-accumulators="fig"/>
<xsl:mode name="other" use-accumulators="a:all"/>
<xsl:template match="/">
  <out>
    <fig><xsl:value-of select="accumulator-after('fig')"/></fig>
    <all><xsl:try><xsl:value-of select="accumulator-after('a:all')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></all>
    <xsl:apply-templates select="doc" mode="other"/>
  </out>
</xsl:template>
<xsl:template match="doc" mode="other">
  <other><xsl:try><xsl:value-of select="accumulator-after('a:all')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try> <xsl:value-of select="accumulator-after('fig')"/></other>
</xsl:template>
</xsl:stylesheet>
