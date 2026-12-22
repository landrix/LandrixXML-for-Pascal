<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- xsl:accumulator has xsl:accumulator-rule children only -->
<xsl:accumulator name="n" initial-value="0"><xsl:accumulator-rule match="fig" select="$value + 1"/><xsl:fallback/></xsl:accumulator>
<xsl:template match="/"><out/></xsl:template>
</xsl:stylesheet>
