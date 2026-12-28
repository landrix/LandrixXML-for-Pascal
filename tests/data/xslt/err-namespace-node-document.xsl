<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- XTDE0420: a namespace node of the source in a document node -->
  <xsl:template match="/"><xsl:apply-templates select="/*/namespace::p"/></xsl:template>
  <xsl:template match="namespace::p"><xsl:variable name="v"><xsl:copy/></xsl:variable><xsl:copy-of select="$v"/></xsl:template>
</xsl:stylesheet>
