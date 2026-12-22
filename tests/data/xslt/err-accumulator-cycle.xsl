<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- XTDE3400: an accumulator that needs its own values -->
<xsl:accumulator name="self" initial-value="0">
  <xsl:accumulator-rule match="*" select="$value + accumulator-before('self')"/>
</xsl:accumulator>
<xsl:mode use-accumulators="self"/>
<xsl:template match="/"><out><xsl:value-of select="accumulator-after('self')"/></out></xsl:template>
</xsl:stylesheet>
