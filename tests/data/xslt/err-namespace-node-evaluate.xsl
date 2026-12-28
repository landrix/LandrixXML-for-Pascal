<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- XTDE3160: a namespace node without a parent as the namespace-context gives no prefixes -->
  <xsl:template match="/"><o><xsl:variable name="v" as="node()*"><xsl:namespace name="p" select="'urn:p'"/></xsl:variable><xsl:evaluate xpath="'count(//*/@p:x)'" context-item="/" namespace-context="$v"/></o></xsl:template>
</xsl:stylesheet>
