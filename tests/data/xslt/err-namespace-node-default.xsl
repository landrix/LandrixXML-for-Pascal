<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- XTDE0440: a default namespace node in an element in no namespace -->
  <xsl:template match="/"><o><xsl:copy-of select="/*/namespace::*[name() = '']"/></o></xsl:template>
</xsl:stylesheet>
