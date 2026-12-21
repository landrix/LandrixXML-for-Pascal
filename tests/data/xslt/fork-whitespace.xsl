<?xml version="1.0" encoding="UTF-8"?>
<!-- white space in xsl:fork under xml:space="preserve": removed (XSLT
     3.0 4.3, xsl:fork is in the list of elements whose white space text
     children are removed whatever xml:space says); Saxon rejects it
     (XTSE0010) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out xml:space="preserve"><xsl:fork>
        <xsl:sequence select="1, 2"/>
      </xsl:fork></out>
  </xsl:template>
</xsl:stylesheet>
