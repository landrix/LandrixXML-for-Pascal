<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- two accumulators of one name and import precedence (XTSE3350) -->
<xsl:accumulator name="a:all" initial-value="0"><xsl:accumulator-rule match="fig" select="$value + 1"/></xsl:accumulator>
<xsl:accumulator name="b:all" initial-value="0" xmlns:b="urn:acc"><xsl:accumulator-rule match="fig" select="$value + 1"/></xsl:accumulator>
<xsl:template match="/"><out/></xsl:template>
</xsl:stylesheet>
