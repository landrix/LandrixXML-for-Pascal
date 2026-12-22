<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- xsl:accumulator-rule with select and content -->
<xsl:accumulator name="n" initial-value="0"><xsl:accumulator-rule match="fig" select="1">x</xsl:accumulator-rule></xsl:accumulator>
<xsl:template match="/"><out/></xsl:template>
</xsl:stylesheet>
