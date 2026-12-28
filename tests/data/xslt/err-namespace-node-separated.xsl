<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- SENR0001: xsl:namespace as the principal result with an item separator -->
  <xsl:output item-separator="|"/>
  <xsl:template match="/"><xsl:namespace name="p" select="'urn:p'"/></xsl:template>
</xsl:stylesheet>
