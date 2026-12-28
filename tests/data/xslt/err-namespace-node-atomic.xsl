<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- XTDE0410: a namespace node of the source after an atomic value -->
  <xsl:template match="/"><o><xsl:sequence select="1, /*/*[1]/namespace::q"/></o></xsl:template>
</xsl:stylesheet>
