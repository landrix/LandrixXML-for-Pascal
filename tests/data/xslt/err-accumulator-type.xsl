<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- a new value that does not match the type of the accumulator -->
<xsl:accumulator name="n" as="xs:integer" initial-value="0">
  <xsl:accumulator-rule match="fig" select="string(@alt)"/>
</xsl:accumulator>
<xsl:mode use-accumulators="n"/>
<xsl:template match="/"><out><xsl:value-of select="accumulator-after('n')"/></out></xsl:template>
</xsl:stylesheet>
