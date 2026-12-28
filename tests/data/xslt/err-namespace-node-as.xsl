<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- XTTE0570: a namespace node where an attribute is declared -->
  <xsl:template match="/"><o><xsl:variable name="v" as="attribute()"><xsl:namespace name="p" select="'urn:p'"/></xsl:variable><xsl:sequence select="$v"/></o></xsl:template>
</xsl:stylesheet>
