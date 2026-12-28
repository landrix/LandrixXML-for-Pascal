<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- XTTE3360: accumulator-after() with a namespace node as the context item -->
  <xsl:mode use-accumulators="#all"/>
  <xsl:accumulator name="a" initial-value="0"><xsl:accumulator-rule match="*" select="$value + 1"/></xsl:accumulator>
  <xsl:template match="/"><o><xsl:for-each select="/*/namespace::p"><xsl:value-of select="accumulator-after('a')"/></xsl:for-each></o></xsl:template>
</xsl:stylesheet>
