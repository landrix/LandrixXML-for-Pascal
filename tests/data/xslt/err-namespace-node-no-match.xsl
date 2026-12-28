<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- XTDE0555: no rule for a namespace node in a mode with on-no-match="fail" -->
  <xsl:mode on-no-match="fail"/>
  <xsl:template match="/"><o><xsl:apply-templates select="/*/namespace::p"/></o></xsl:template>
</xsl:stylesheet>
