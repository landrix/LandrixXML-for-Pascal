<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- an empty comment or processing instruction is a child: the element
     around it in xsl:where-populated is not deemed empty -->
<xsl:template match="/">
  <out>
    <xsl:where-populated>
      <comment><xsl:comment/></comment>
      <pi><xsl:processing-instruction name="p"/></pi>
      <kept><xsl:comment>k</xsl:comment></kept>
    </xsl:where-populated>
  </out>
</xsl:template>
</xsl:stylesheet>
