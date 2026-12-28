<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- generate-id() in a temporary tree with an element as its root: numbered
       from 0 on, as with a document node -->
  <xsl:template match="/">
    <xsl:variable name="e" as="element()"><e><g/></e></xsl:variable>
    <xsl:variable name="t"><e><g/></e></xsl:variable>
    <out><xsl:value-of select="($e, $e/g, $e/namespace::xml, $t, $t/e, $t/e/g) ! generate-id()"/></out>
  </xsl:template>
</xsl:stylesheet>
