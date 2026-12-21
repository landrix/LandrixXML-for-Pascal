<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:break as the last instruction of xsl:try and of xsl:catch -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:param name="zero" select="0"/>
  <xsl:template match="/">
    <out>
      <xsl:iterate select="1 to 5">
        <xsl:choose>
          <xsl:when test=". = 2">
            <xsl:try>
              <two/>
              <xsl:break/>
              <xsl:catch select="'wrong'"/>
            </xsl:try>
          </xsl:when>
          <xsl:otherwise><n><xsl:value-of select="."/></n></xsl:otherwise>
        </xsl:choose>
      </xsl:iterate>
      <xsl:iterate select="1 to 5">
        <xsl:choose>
          <xsl:when test=". = 3">
            <xsl:try>
              <three/>
              <xsl:value-of select=". idiv $zero"/>
              <xsl:catch>
                <caught/>
                <xsl:break/>
              </xsl:catch>
            </xsl:try>
          </xsl:when>
          <xsl:otherwise><m><xsl:value-of select="."/></m></xsl:otherwise>
        </xsl:choose>
      </xsl:iterate>
    </out>
  </xsl:template>
</xsl:stylesheet>
