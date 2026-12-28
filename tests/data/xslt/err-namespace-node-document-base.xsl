<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- XTDE1162: document() with a namespace node as the base, which has no base URI -->
  <xsl:template match="/"><o><xsl:value-of select="count(document('d.xml', /*/namespace::p))"/></o></xsl:template>
</xsl:stylesheet>
